# SML Debt Payoff Simulator (`debt_payoff.sml`)

Functional debt payoff simulator and strategy comparison runner implemented in Standard ML. It reads pipe-delimited debt records from disk, models monthly interest accrual, minimum payments, optional rollover of freed minimum payments, and strategy-based ordering without mutating state.

## Core Types and Constants

| Name | Type / Value | Role |
| :--- | :--- | :--- |
| `strategy` | `datatype` | Selects `Snowball`, `Avalanche`, `SnowballRollover`, or `AvalancheRollover`. |
| `debt` | `{name : string, balance : real, apr : real, minPay : real}` | Holds debt account details, annual percentage rate (`apr`), and scheduled minimum payment (`minPay`). |
| `result` | `{months : int, totalInterest : real}` | Holds simulation output: elapsed months and cumulative interest accrued. |
| `eps` | `0.0001` (`real`) | Paid-off balance threshold (`balance <= eps` treats a debt as paid). |
| Month cap | `600` (`int`) | Maximum simulation loop limit inside `simulate` (`months >= 600`). |

## Simulation and Strategy Functions

* **`isPaid : debt -> bool`** — Returns `true` when `#balance d <= eps`.
* **`accrueMonth : debt list -> debt list * real`** — Recursively accrues monthly interest (`balance * (apr / 12.0)`) on unpaid debts and returns `(updatedDebts, monthInterest)`.
* **`applyMinimums : debt list -> debt list`** — Applies up to `#minPay d` to unpaid debts and returns a new debt list.
* **`insertBy`, `sortBy`, `snowballOrder`, `avalancheOrder`** — Orders debts non-mutatively by lowest balance (`Snowball`) or highest APR (`Avalanche`).
* **`applyExtra : real * debt list -> debt list`** — Applies remaining extra budget across ordered debts while `budget > eps` and the debt is unpaid.
* **`totalMinPay` and `applyMinimumsWithFreed`** — Calculates scheduled minimum payments and freed rollover budget (`Real.max (0.0, scheduledTotal - actualMinPaid)`).
* **`usesRollover` and `comparatorFor`** — Maps each `strategy` value to rollover behavior and debt ordering order.
* **`simulate : strategy * real * debt list -> result`** — Runs the recursive monthly loop (`loop (0, 0.0, debts)`) until all debts are paid (`List.all isPaid`) or `months >= 600`.

## Input Parsing and Comparison Entry Points

* **`stripBom` and `trim`** — Strips a leading UTF-8 BOM (`\239\187\191`) if present and trims whitespace.
* **`parseNonNegReal` and `parseDebtLine`** — Parses blank lines as `NONE` and non-blank `name|balance|apr|minPay` lines as `SOME debt`, raising `Fail` with line numbers on malformed or negative inputs.
* **`loadDebtsFromFile : string -> debt list`** — Reads debt records from disk, closes the input stream safely on normal exit or error, and raises `Fail` if empty.
* **`formatReal`, `formatStrategy`, `printStrategyResult`** — Formats numbers to two decimal places and prints `<Strategy> -> Months: <m>, Total Interest: $<i.ii>`.
* **`compareStrategies` and `compareStrategiesFromFile`** — Compares two strategies on the same debt list and prints their interest difference.
* **`runComparison` and `runComparisonFromFile`** — Runs all four strategies and prints interest savings across base and rollover comparisons.

## Example Usage

```sml
use "debt_payoff.sml";
runComparisonFromFile (200.0, "samples/sample_debts.txt");
compareStrategiesFromFile (SnowballRollover, AvalancheRollover, 300.0, "samples/large_debts.txt");