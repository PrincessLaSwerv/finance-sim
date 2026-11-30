(* debt_payoff.sml *)

datatype strategy =
    Snowball
  | Avalanche
  | SnowballRollover
  | AvalancheRollover

type debt = {
    name : string,
    balance : real,
    apr : real,
    minPay : real
}

type result = {
    months : int,
    totalInterest : real
}

val eps = 0.0001

fun isPaid (d : debt) = #balance d <= eps

(* Accrue one month of interest on active debts *)
fun accrueMonth [] = ([], 0.0)
  | accrueMonth (d :: ds) =
    let
        val (rest, accInt) = accrueMonth ds
    in
        if isPaid d then
            (d :: rest, accInt)
        else
            let
                val interest = (#balance d) * (#apr d / 12.0)
                val updated = {
                    name = #name d,
                    balance = (#balance d) + interest,
                    apr = #apr d,
                    minPay = #minPay d
                }
            in
                (updated :: rest, accInt + interest)
            end
    end

(* Apply minimum payments across all active debts *)
fun applyMinimums [] = []
  | applyMinimums (d :: ds) =
    if isPaid d then
        d :: applyMinimums ds
    else
        let
            val pay = Real.min (#balance d, #minPay d)
            val updated = {
                name = #name d,
                balance = (#balance d) - pay,
                apr = #apr d,
                minPay = #minPay d
            }
        in
            updated :: applyMinimums ds
        end

(* Simple insertion sort to order which debts are priority cleanly without mutating *)
fun insertBy cmp x [] = [x]
  | insertBy cmp x (y :: ys) =
    if cmp (x, y) then x :: y :: ys
    else y :: insertBy cmp x ys

fun sortBy cmp [] = []
  | sortBy cmp (x :: xs) = insertBy cmp x (sortBy cmp xs)

fun snowballOrder (a : debt, b : debt) = #balance a < #balance b
fun avalancheOrder (a : debt, b : debt) = #apr a > #apr b

(* Apply extra budget to ordered target debts *)
fun applyExtra (budget, []) = []
  | applyExtra (budget, d :: ds) =
    if budget <= eps orelse isPaid d then
        d :: applyExtra (budget, ds)
    else
        let
            val pay = Real.min (#balance d, budget)
            val updated = {
                name = #name d,
                balance = (#balance d) - pay,
                apr = #apr d,
                minPay = #minPay d
            }
        in
            updated :: applyExtra (budget - pay, ds)
        end

(* Compute total scheduled minimum payments and rolled-over freed minimums *)
fun totalMinPay ([] : debt list) : real = 0.0
  | totalMinPay ((d : debt) :: ds) = #minPay d + totalMinPay ds

fun applyMinimumsWithFreed ([] : debt list, _ : real) : debt list * real = ([], 0.0)
  | applyMinimumsWithFreed (debts : debt list, scheduledTotal : real) =
    let
        val afterMins = applyMinimums debts
        fun sumPaid ([] : debt list, [] : debt list) : real = 0.0
          | sumPaid ((prev : debt) :: bs, (curr : debt) :: cs) =
            if isPaid prev then sumPaid (bs, cs)
            else ((#balance prev) - (#balance curr)) + sumPaid (bs, cs)
          | sumPaid _ = 0.0
        val actualMinPaid = sumPaid (debts, afterMins)
        val freed = Real.max (0.0, scheduledTotal - actualMinPaid)
    in
        (afterMins, freed)
    end

fun usesRollover SnowballRollover = true
  | usesRollover AvalancheRollover = true
  | usesRollover _ = false

fun comparatorFor Snowball = snowballOrder
  | comparatorFor SnowballRollover = snowballOrder
  | comparatorFor Avalanche = avalancheOrder
  | comparatorFor AvalancheRollover = avalancheOrder

(* Recursive monthly simulation *)
fun simulate (strat, extraBudget, debts) =
    let
        val cmp = comparatorFor strat
        val rollover = usesRollover strat
        val scheduledTotal = totalMinPay debts

        fun loop (months, totalInt, currentDebts) =
            if List.all isPaid currentDebts orelse months >= 600 then
                { months = months, totalInterest = totalInt }
            else
                let
                    val (withInt, monthInt) = accrueMonth currentDebts
                    val (afterMins, freedMin) =
                        if rollover then applyMinimumsWithFreed (withInt, scheduledTotal)
                        else (applyMinimums withInt, 0.0)
                    val monthExtra = extraBudget + freedMin
                    val ordered = sortBy cmp afterMins
                    val afterExtra = applyExtra (monthExtra, ordered)
                in
                    loop (months + 1, totalInt + monthInt, afterExtra)
                end
    in
        loop (0, 0.0, debts)
    end

(* Converts Real into String *)
fun formatReal r = Real.fmt (StringCvt.FIX (SOME 2)) r

(* Beginning of file reading *)
fun stripBom (s : string) : string =
    let
        val bom = "\239\187\191"
    in
        if String.isPrefix bom s then
            String.extract (s, size bom, NONE)
        else
            s
    end

fun trim (s : string) : string =
    let
        val str = stripBom s
        fun isSpace c = Char.isSpace c
        val n = size str
        fun findStart i =
            if i >= n then n
            else if isSpace (String.sub (str, i)) then findStart (i + 1)
            else i
        fun findEnd j =
            if j < 0 then ~1
            else if isSpace (String.sub (str, j)) then findEnd (j - 1)
            else j
        val sIdx = findStart 0
        val eIdx = findEnd (n - 1)
    in
        if sIdx > eIdx then ""
        else String.substring (str, sIdx, eIdx - sIdx + 1)
    end

fun parseNonNegReal (label : string, lineNum : int, raw : string) : real =
    let
        val cleaned = trim raw
        fun fail () =
            raise Fail ("Line " ^ Int.toString lineNum ^ ": invalid " ^ label ^ " \"" ^ raw ^ "\"")
    in
        case Real.fromString cleaned of
            SOME v =>
            if not (Real.isFinite v) orelse v < 0.0 then
                fail ()
            else
                v
          | NONE =>
            fail ()
    end

fun parseDebtLine (lineNum : int, rawLine : string) : debt option =
    let
        val line = trim rawLine
    in
        if line = "" then
            NONE
        else
            case map trim (String.fields (fn c => c = #"|") line) of
                [nm, balStr, aprStr, minStr] =>
                if nm = "" then
                    raise Fail ("Line " ^ Int.toString lineNum ^ ": missing debt name")
                else
                    SOME {
                        name = nm,
                        balance = parseNonNegReal ("balance", lineNum, balStr),
                        apr = parseNonNegReal ("apr", lineNum, aprStr),
                        minPay = parseNonNegReal ("minPay", lineNum, minStr)
                    }
              | _ =>
                raise Fail ("Line " ^ Int.toString lineNum ^ ": expected 4 pipe-separated fields")
    end

fun loadDebtsFromFile (path : string) : debt list =
    let
        val ins = TextIO.openIn path
        fun readLines (lineNum : int, acc : debt list) : debt list =
            case TextIO.inputLine ins of
                NONE => rev acc
              | SOME line =>
                let
                    val nextAcc =
                        case parseDebtLine (lineNum, line) of
                            NONE => acc
                          | SOME d => d :: acc
                in
                    readLines (lineNum + 1, nextAcc)
                end
        val debts = (readLines (1, [])) handle ex => (TextIO.closeIn ins; raise ex)
    in
        TextIO.closeIn ins;
        if null debts then
            raise Fail ("No debt entries found in file: " ^ path)
        else
            debts
    end

(* Helper function for compareStrategies *)
fun formatStrategy (s : strategy) : string =
    case s of
        Snowball => "Snowball"
      | Avalanche => "Avalanche"
      | SnowballRollover => "SnowballRollover"
      | AvalancheRollover => "AvalancheRollover"

(* Helper function for print *)
fun printStrategyResult (s : strategy, res : result) : unit =
    print (formatStrategy s ^
           " -> Months: " ^ Int.toString (#months res) ^
           ", Total Interest: $" ^ formatReal (#totalInterest res) ^ "\n")

fun compareStrategies (s1 : strategy, s2 : strategy, extra : real, debts : debt list) : unit =
    let
        val r1 = simulate (s1, extra, debts)
        val r2 = simulate (s2, extra, debts)
        val interestDiff = (#totalInterest r1) - (#totalInterest r2)
    in
        printStrategyResult (s1, r1);
        printStrategyResult (s2, r2);
        print ("Interest Difference (" ^ formatStrategy s1 ^ " minus " ^ formatStrategy s2 ^ "): $" ^
               formatReal interestDiff ^ "\n")
    end

fun compareStrategiesFromFile (s1 : strategy, s2 : strategy, extra : real, path : string) : unit =
    compareStrategies (s1, s2, extra, loadDebtsFromFile path)

fun runComparison (extra : real, debts : debt list) : unit =
    let
        val sb = simulate (Snowball, extra, debts)
        val av = simulate (Avalanche, extra, debts)
        val sbr = simulate (SnowballRollover, extra, debts)
        val avr = simulate (AvalancheRollover, extra, debts)
        val savedBase = (#totalInterest sb) - (#totalInterest av)
        val savedRoll = (#totalInterest sbr) - (#totalInterest avr)
        val savedSbRoll = (#totalInterest sb) - (#totalInterest sbr)
        val savedAvRoll = (#totalInterest av) - (#totalInterest avr)
    in
        printStrategyResult (Snowball, sb);
        printStrategyResult (Avalanche, av);
        printStrategyResult (SnowballRollover, sbr);
        printStrategyResult (AvalancheRollover, avr);
        print ("Interest Saved (Avalanche vs Snowball):                 $" ^ formatReal savedBase ^ "\n");
        print ("Interest Saved (AvalancheRollover vs SnowballRollover): $" ^ formatReal savedRoll ^ "\n");
        print ("Interest Saved (SnowballRollover vs Snowball):          $" ^ formatReal savedSbRoll ^ "\n");
        print ("Interest Saved (AvalancheRollover vs Avalanche):        $" ^ formatReal savedAvRoll ^ "\n")
    end

fun runComparisonFromFile (extra : real, path : string) : unit =
    runComparison (extra, loadDebtsFromFile path)