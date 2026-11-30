# Finance Debt Payoff Simulator (`finance-sim`)

Side-by-side debt payoff simulator and strategy comparison tool implemented in **Standard ML** (functional paradigm) and **Python** (imperative paradigm). Both implementations read pipe-delimited debt records, simulate monthly interest accrual, minimum payments, freed-minimum rollover, and extra payment allocation across four payoff strategies:

- `Snowball` / `SnowballRollover` (lowest balance first)
- `Avalanche` / `AvalancheRollover` (highest APR first)

## Repository Layout

- `sml/debt_payoff.sml` — Functional Standard ML implementation and CLI.
- `python/debt_payoff.py` — Imperative Python implementation and CLI.
- `docs/sml-debt-payoff.md` — Reference documentation for the SML simulator.
- `docs/python/` — Generated `pdoc` HTML documentation for the Python simulator.
- `samples/` — Sample pipe-delimited debt input files (if present).
- `PAPER.md` — The final term project analysis paper.

## Input File Format

Each non-empty line uses four pipe-separated fields (`|`):

```text
name|balance|apr|minPay