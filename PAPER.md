# Comparing Functional and Imperative Debt Payoff Simulators in Standard ML and Python

## 1. Project Summary and Domain Overview

Personal debt repayment involves multi-account financial schedules where interest accrues periodically, minimum obligations must be satisfied, and surplus funds are directed toward specific balances according to a chosen payoff heuristic. To explore how programming language paradigms shape domain modeling, state management, and control flow on a concrete numerical problem, this project implements a debt payoff simulator across two distinct paradigms: a functional implementation in Standard ML (`debt_payoff.sml`) and an imperative implementation in Python (`python/debt_payoff.py`).

Both implementations share the same core financial model and input schema. Debt records are supplied as pipe-delimited entries (`name|balance|apr|minPay`) representing an account label, current principal balance, annual percentage rate (APR), and scheduled monthly minimum payment. Each simulated month advances the financial state through a sequence of rules:

1. **Monthly Interest Accrual:** Active accounts with remaining balances above a small floating-point epsilon (`EPS`) accrue monthly interest equal to $\text{balance} \times \left(\frac{\text{APR}}{12.0}\right)$, increasing the account balance and adding to cumulative interest paid.
2. **Minimum Payments and Rollover Calculation:** Each active account receives up to its scheduled minimum payment (capped by its remaining balance). When a strategy enables rollover, any difference between scheduled minimums and actual payments—arising when accounts are paid off or nearly paid off—becomes additional monthly payoff capacity (`freed` / rollover bonus).
3. **Prioritized Extra Payments:** A user-specified extra monthly budget, combined with any rollover funds when applicable, is distributed across debts ordered according to the selected strategy.
4. **Termination Conditions:** Simulation proceeds month by month until every debt balance is effectively paid off or a hard cap of `600` months (50 years) is reached, returning the total elapsed months and cumulative interest accrued.

The project evaluates four payoff strategies over the same initial debt dataset:

* **Snowball:** Prioritizes debts with the smallest current balance first, without rolling over freed minimum payments.
* **Avalanche:** Prioritizes debts with the highest APR first, without rolling over freed minimum payments.
* **Snowball Rollover:** Prioritizes smallest balances first while redirecting freed minimum payments into the monthly payoff pool.
* **Avalanche Rollover:** Prioritizes highest APRs first while redirecting freed minimum payments into the monthly payoff pool.

Comparing all four strategies against a single input dataset makes the simulator an effective vehicle for examining paradigm trade-offs. Evaluating multiple strategies over identical starting state highlights how functional immutability and imperative in-place mutation behave when data is reused, while the monthly step-and-stop structure contrasts recursive state transitions against explicit loop bounds and early exits.

---

## 2. Architectural Design in Standard ML and Python

Although both programs compute the same monthly payoff mechanics and strategy rankings, their internal architectures reflect their respective paradigms.

### Functional Architecture in Standard ML

The Standard ML implementation (`debt_payoff.sml`) organizes the simulation around immutable data structures, algebraic data types, pattern matching, and tail-style recursion. Rather than maintaining mutable objects that change over time, each stage of a month takes an input debt list and produces a new debt list along with scalar metrics such as accrued interest or freed rollover funds.

A closed `datatype strategy` enumerates the four supported payoff modes (`Snowball`, `Avalanche`, `SnowballRollover`, and `AvalancheRollover`). Helper functions such as `usesRollover` and `comparatorFor` map strategy values to boolean rollover flags and comparison predicates via pattern matching. The core `simulate` routine drives a recursive `loop` carrying `(months, totalInterest, currentDebts)`. On each iteration, it checks termination (`List.all isPaid currentDebts orelse months >= 600`), computes interest via `accrueMonth`, applies minimum payments and rollover calculation via `applyMinimumsWithFreed`, sorts debts according to the active comparator, applies extra payments via `applyExtra`, and recurses with incremented counters and the newly constructed debt list.

### Imperative Architecture in Python

The Python implementation (`python/debt_payoff.py`) models the simulation around mutable state, explicit iteration, and sequential commands. Debt accounts are represented as records/objects whose balances are updated in place as interest accrues, minimum payments are deducted, and extra payments are applied.

A `while` loop (`while months < MAX_MONTHS:`) governs simulation progression using explicit loop variables (`months` and `total_interest`) alongside an early exit (`if all(d.balance <= EPS for d in debts): break`) once all balances are paid off. Within each monthly pass, imperative statements and helper routines mutate account balances (`d.balance`) and accumulate totals directly. Because strategy comparison runs multiple simulations over a shared input dataset, the imperative workflow must explicitly clone or copy the initial debt collection before mutating balances for a given strategy run so one strategy's balance reductions do not leak into subsequent runs. Around the core simulation functions, Python also provides structured entry points and docstrings that support command-line execution and reference documentation generation.

---

## 3. Significant Advantages of Standard ML (Functional Programming)

### 3.1 Compiler-Enforced Immutability and Safe Multi-Strategy Reuse

One of the most consequential advantages of Standard ML in this simulator is that bindings and standard list/record structures are immutable by default. When functions such as `accrueMonth`, `applyMinimumsWithFreed`, and `applyExtra` process a `debt list`, they do not overwrite existing fields or mutate list cells in place. Instead, recursion and the list constructor (`::`) construct new cons cells and updated debt records while leaving prior lists intact.

In debt_payoff.sml, accrueMonth transforms a debt list recursively as follows:

```sml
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
```

When `accrueMonth` reaches the base case `[]`, it returns a fresh empty list and `0.0` accrued interest. For a non-empty list `d :: ds`, it recurses on the tail `ds` first to obtain `(rest, accInt)`. If `d` is already paid (`isPaid d`), it prepends `d` onto `rest` using `::` without mutating `ds` or the original list. If `d` still carries an unpaid balance, it calculates `interest` and constructs a fresh `updated` record with the new `balance` rather than modifying a field in place.

This immutability provides a major practical advantage in `runComparison`, where all four strategies (`Snowball`, `Avalanche`, `SnowballRollover`, and `AvalancheRollover`) are evaluated against the exact same `debts` list:

```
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
```

Because `debts` cannot be mutated, there is zero risk of accidental aliasing or state corruption across strategy evaluations. A developer cannot forget to clone the initial dataset before calling `simulate` for the second, third, or fourth strategy—the language semantics guarantee that `debts` retains its initial balances across every call.

### 3.2 Exhaustive `datatype` Definitions and Compile-Time Pattern Matching Safety

A second major advantage of Standard ML is its ability to model closed domain sets using an algebraic `datatype` paired with compiler-checked pattern matching. In a debt payoff simulator, strategy selection governs both sorting order and whether freed minimum payments roll over. Representing strategies as an open set of strings or integer codes invites silent bugs from typos, invalid values, or forgotten branches when a new strategy is added.

In Standard ML, `datatype strategy` defines a closed set of constructors at compile time:

```sml
datatype strategy =
    Snowball
  | Avalanche
  | SnowballRollover
  | AvalancheRollover

fun comparatorFor Snowball = snowballOrder
  | comparatorFor SnowballRollover = snowballOrder
  | comparatorFor Avalanche = avalancheOrder
  | comparatorFor AvalancheRollover = avalancheOrder
```

Because `strategy` is a closed algebraic type, the SML type checker verifies pattern matches statically. In functions like `comparatorFor` that explicitly match every constructor, omitting a strategy variant or introducing a misspelled constructor name produces a compile-time error rather than a subtle runtime failure. Furthermore, the compiler warns about redundant or unreachable match arms, helping keep strategy dispatch logic clean and well-structured as the codebase evolves.

### 3.3 Predictable Dataflow and Pure Step Composition

Structuring the monthly simulation around pure functions with explicit inputs and outputs makes individual rules easier to reason about in isolation. Each function in the monthly pipeline—interest accrual, minimum payment and rollover calculation, sorting, and extra payment allocation—receives explicit arguments and returns explicit values rather than reading or writing hidden mutable state.

This explicit dataflow narrows the scope of debugging. If total interest or rollover allocation behaves unexpectedly in a given month, each stage's inputs and outputs are well-defined values passed through `let` bindings in the recursive `loop` (Not a traditional 'loop'). Even though recursion requires careful attention to base cases and accumulator updates, the absence of hidden side effects makes each transformation self-contained and straightforward to verify.

---

## 4. Significant Advantages of Python (Imperative Programming)

### 4.1 Direct In-Place State Updates and Fewer Intermediate List Allocations During a Pass

While Standard ML excels at preventing cross-run state corruption through immutability, Python's imperative model shines when updating state step by step within a single simulation pass. In a monthly simulation loop, each account's balance changes as interest accrues, minimum payments are applied, and extra payments are distributed, while running totals like `months` and `total_interest` advance over time.

Mutating fields and counters directly in place avoids allocating brand-new list spines and full debt records on every sub-step of a single simulation pass:

```
# Accrue monthly interest in place
for d in debts:
    if d.balance > EPS:
        interest = d.balance * (d.apr / 12.0)
        d.balance += interest
        total_interest += interest

```

For developers accustomed to stateful domain models, updating `d.balance` and `total_interest` directly maps naturally onto the mental model of a financial ledger changing month by month. Rather than reconstructing entire records at each intermediate transformation, object attributes and running accumulators update immediately within the active pass.

### 4.2 Explicit Loop Bounds, Clear Termination Conditions, and Early Exits

Another significant advantage of Python's imperative style is how directly it expresses loop bounds, stopping conditions, and early exits. Debt payoff simulations have two natural reasons to terminate: either every debt balance has been paid off (`d.balance <= EPS`), or the simulation has reached its maximum horizon (`MAX_MONTHS`) without completing payoff.

In Python, a `while` loop pairs an explicit upper bound with direct early-exit and loop-break statements:

```
while months < MAX_MONTHS:
    if all(d.balance <= EPS for d in debts):
        break
    ...
    for d in ordered:
        if remaining_extra <= EPS:
            break
        if d.balance > EPS:
            pay = min(d.balance, remaining_extra)
            d.balance -= pay
            remaining_extra -= pay

    months += 1

```

This structure makes loop bounds and termination rules immediately visible in the control flow. Checking `all(d.balance <= EPS for d in debts)` at the top of the iteration exits the simulation cleanly once all balances are cleared, and breaking out of the extra-payment loop once `remaining_extra <= EPS` stops unnecessary work as soon as monthly surplus funds are exhausted—without translating stopping rules into recursive base cases or threading extra state tuples through recursive calls.

### 4.3 Practical Ergonomics, CLI Tooling, and Ecosystem Integration

Beyond core loop semantics, implementing the simulator in Python highlighted substantial practical advantages from its standard library and tooling ecosystem. Wrapping simulation routines in a command-line interface with `argparse` allows users to supply input file paths, extra monthly payment amounts, and options directly from a shell without editing source code or invoking an interactive interpreter session.

In addition, Python's docstring conventions and ecosystem tools (such as `pdoc`) make it straightforward to generate browsable reference documentation directly from module, class, and function docstrings and type annotations. While CLI argument parsing and HTML doc generation are ecosystem and tooling strengths rather than imperative language semantics themselves, they noticeably reduce friction when turning a simulation script into a usable tool with documentation.

---

## 5. Implementation Experience

Building the same debt payoff simulator in both languages provided a direct contrast in developer workflow, mental effort, and debugging experience.

### Implementing the Standard ML Version

Writing the Standard ML implementation was noticeably less intuitive and less familiar at the outset. Because functional decomposition avoids mutable loops and relies on standard library primitives that differ from mainstream imperative languages, I spent significant time exploring the SML Basis Library to understand available list, string, and input/output functions and to check whether built-in helpers could simplify common tasks. Reading and parsing plain-text `.txt` debt files was especially unfamiliar compared to imperative file handling, requiring careful attention to stream operations, line splitting, and string-to-number conversions at the boundary of the program.

Debugging in Standard ML also presented distinct challenges because designing and tracing recursion requires a careful, disciplined process. Every recursive helper had to maintain exact invariants across its base case, recursive call, and reconstructed return tuple (`accrueMonth` returning `(updated :: rest, accInt + interest)`, for example). When an accumulator or list construction step was slightly off, tracing execution required thinking structurally about call frames rather than stepping through sequential variable mutations. At the same time, Standard ML's strict type checker was genuinely helpful during development: compiler errors pinpointed mismatched tuple types, missing record fields, and incomplete pattern matches immediately, allowing me to iterate systematically until the code compiled cleanly.

### Implementing the Python Version

By contrast, implementing the Python version felt substantially more comfortable and intuitive. Because imperative control flow aligns closely with how step-by-step financial processes are conceptualized, reading and following the program logic was straightforward from start to finish. Being able to trace execution directly through top-level sequential statements, `for` iterations over the debt list, and the governing `while` loop made it easy to verify each phase of a simulated month—interest accrual, minimum payments, rollover calculation, and extra payment distribution—at a glance.

The primary trade-off in that comfort was remembering that readability and directness come with responsibility for managing state manually: ensuring floating-point comparisons consistently respected `EPS` thresholds and ensuring initial debt state was properly isolated across multiple strategy runs so in-place mutations did not carry over from one simulation to the next.

---
## 6. Paradigm Nuances and Trade-Offs in Practice

Implementing the same problem in both languages also revealed important nuances where boundaries between paradigms are not absolute.

### In-Place Mutation vs. Safe Reuse Across Runs

The clearest trade-off between the two implementations lies in how state is shared across multiple strategy evaluations. Standard ML's immutability makes reusing `debts` across `Snowball`, `Avalanche`, `SnowballRollover`, and `AvalancheRollover` completely safe by construction. Conversely, Python's idiomatic in-place mutation makes a single pass direct and concise, but introduces a side-effect hazard when the same initial debts are simulated under multiple strategies: mutating `d.balance` during the first strategy alters the balances seen by the second strategy unless the debt list or debt objects are explicitly copied before each run.

### Language Defaults vs. Developer Convention in Python

A natural question when comparing functional SML and imperative Python is whether Python can avoid mutating data in place and therefore avoid cloning initial debt lists between strategy runs. Yes—Python supports immutable-style patterns, such as defining a frozen dataclass (`@dataclass(frozen=True)`), returning new instances via `dataclasses.replace(...)`, or building new lists instead of mutating existing objects.

However, doing so in Python is a **coding convention enforced by developer discipline**, not a guarantee enforced by the language runtime or compiler. Nothing in Python prevents an accidental attribute assignment on a non-frozen object or a careless mutation inside a helper function, nor does Python provide closed algebraic `datatype` exhaustiveness checking out of the box in the way Standard ML does. Conversely, Standard ML makes immutability and static type/pattern checking the default foundation of the language, while requiring more deliberate thought when modeling step-by-step state progression via recursion.

### Boundary I/O and Simulation Core

File reading and parsing illustrate another architectural boundary shared by both programs. Loading pipe-delimited debt records interacts with external disk state and potential format or I/O errors. In Standard ML, `runComparisonFromFile` isolates that side effect at the outer boundary (`runComparison (extra, loadDebtsFromFile path)`), passing a clean immutable `debt list` into pure simulation routines. In Python, file reading, object instantiation, and loop execution sit comfortably within a sequential procedural flow, yet keeping file parsing separate from the monthly simulation loop preserves clean testability across both designs.

---

## 7. Reflection on the Dual-Language Experience

Building the debt payoff simulator in both Standard ML and Python reinforced that neither paradigm is universally superior; each excels at different aspects of program structure and maintenance:

* **Standard ML** shines at **correctness by construction**—protecting shared input datasets from accidental mutation across `runComparison` strategy evaluations and using `datatype` definitions and pattern matching to keep strategy handling type-safe and complete.

* **Python** shines at **direct, readable iteration and practical tooling**—expressing monthly progression, explicit `while` loop bounds, early exits (`break`), and in-place updates clearly, while benefiting from mature standard-library CLI parsing and documentation tooling.

Evaluating the same financial domain across both languages turned abstract paradigm concepts—immutability, algebraic types, in-place mutation, and explicit loop control—into concrete engineering trade-offs observed directly in working code.