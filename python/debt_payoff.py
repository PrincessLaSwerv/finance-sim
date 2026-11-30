from dataclasses import dataclass
from enum import Enum
import math
from pathlib import Path
import argparse

EPS = 1e-4
MAX_MONTHS = 600


class Strategy(Enum):
    """Supported debt payoff strategies, with or without freed-minimum rollover."""
    SNOWBALL = "Snowball"
    AVALANCHE = "Avalanche"
    SNOWBALL_ROLLOVER = "SnowballRollover"
    AVALANCHE_ROLLOVER = "AvalancheRollover"


@dataclass
class Debt:
    """Single debt account with current balance, APR, and scheduled minimum payment."""
    name: str
    balance: float
    apr: float
    min_pay: float


def load_debts(path: str | Path) -> list[Debt]:
    """Load pipe-delimited debt records (name|balance|apr|minPay) from a file."""
    debts: list[Debt] = []
    with Path(path).open("r", encoding="utf-8-sig") as f:
        for line_num, raw in enumerate(f, start=1):
            line = raw.strip()
            if not line:
                continue
            parts = [p.strip() for p in line.split("|")]
            if len(parts) != 4 or not parts[0]:
                raise ValueError(f"Line {line_num}: invalid debt row")
            vals: list[float] = []
            for label, token in zip(("balance", "apr", "minPay"), parts[1:]):
                try:
                    num = float(token)
                except ValueError as exc:
                    raise ValueError(f"Line {line_num}: invalid {label}") from exc
                if not math.isfinite(num) or num < 0.0:
                    raise ValueError(f"Line {line_num}: invalid {label}")
                vals.append(num)
            debts.append(Debt(parts[0], vals[0], vals[1], vals[2]))
    if not debts:
        raise ValueError(f"No debt entries found in file: {path}")
    return debts


def simulate(strategy: Strategy, extra: float, base_debts: list[Debt]) -> tuple[int, float]:
    """Simulate monthly payoff in place up to MAX_MONTHS and return (months, total_interest)."""
    # Clone per simulation so caller's input list is not mutated across runs
    debts = [Debt(d.name, d.balance, d.apr, d.min_pay) for d in base_debts]
    rollover = strategy in (Strategy.SNOWBALL_ROLLOVER, Strategy.AVALANCHE_ROLLOVER)
    by_balance = strategy in (Strategy.SNOWBALL, Strategy.SNOWBALL_ROLLOVER)
    scheduled_min = sum(d.min_pay for d in debts)

    months = 0
    total_interest = 0.0

    while months < MAX_MONTHS:
        if all(d.balance <= EPS for d in debts):
            break

        # Accrue monthly interest in place
        for d in debts:
            if d.balance > EPS:
                interest = d.balance * (d.apr / 12.0)
                d.balance += interest
                total_interest += interest

        # Apply minimums and track freed minimum budget if rollover is enabled
        min_paid = 0.0
        for d in debts:
            if d.balance > EPS:
                pay = min(d.balance, d.min_pay)
                d.balance -= pay
                min_paid += pay

        freed = max(0.0, scheduled_min - min_paid) if rollover else 0.0

        # Order targets and apply extra payment in place
        ordered = sorted(
            debts,
            key=lambda d: d.balance if by_balance else -d.apr,
        )
        remaining_extra = extra + freed
        for d in ordered:
            if remaining_extra <= EPS:
                break
            if d.balance > EPS:
                pay = min(d.balance, remaining_extra)
                d.balance -= pay
                remaining_extra -= pay

        months += 1

    return months, total_interest


def _print_result(strategy: Strategy, months: int, total_interest: float) -> None:
    print(f"{strategy.value} -> Months: {months}, Total Interest: ${total_interest:.2f}")


def compare_two(s1: Strategy, s2: Strategy, extra: float, path: str | Path) -> None:
    """Simulate two strategies on base_debts and print their results and interest difference."""
    debts = load_debts(path)
    m1, i1 = simulate(s1, extra, debts)
    m2, i2 = simulate(s2, extra, debts)
    _print_result(s1, m1, i1)
    _print_result(s2, m2, i2)
    print(f"Interest Difference ({s1.value} minus {s2.value}): ${i1 - i2:.2f}")


def run_comparison(extra: float, base_debts: list[Debt]) -> None:
    """Run all four payoff strategies and print payoff metrics plus interest-savings comparisons."""
    sb_m, sb_i = simulate(Strategy.SNOWBALL, extra, base_debts)
    av_m, av_i = simulate(Strategy.AVALANCHE, extra, base_debts)
    sbr_m, sbr_i = simulate(Strategy.SNOWBALL_ROLLOVER, extra, base_debts)
    avr_m, avr_i = simulate(Strategy.AVALANCHE_ROLLOVER, extra, base_debts)

    _print_result(Strategy.SNOWBALL, sb_m, sb_i)
    _print_result(Strategy.AVALANCHE, av_m, av_i)
    _print_result(Strategy.SNOWBALL_ROLLOVER, sbr_m, sbr_i)
    _print_result(Strategy.AVALANCHE_ROLLOVER, avr_m, avr_i)

    print(f"Interest Saved (Avalanche vs Snowball): ${sb_i - av_i:.2f}")
    print(f"Interest Saved (AvalancheRollover vs SnowballRollover): ${sbr_i - avr_i:.2f}")
    print(f"Interest Saved (SnowballRollover vs Snowball): ${sb_i - sbr_i:.2f}")
    print(f"Interest Saved (AvalancheRollover vs Avalanche): ${av_i - avr_i:.2f}")


def run_comparison_from_file(extra: float, path: str | Path) -> None:
    run_comparison(extra, load_debts(path))

def _parse_strategy(raw: str) -> Strategy:
    for strat in Strategy:
        if strat.value.lower() == raw.strip().lower():
            return strat
    valid = ", ".join(s.value for s in Strategy)
    raise argparse.ArgumentTypeError(f"Unknown strategy '{raw}'. Choose from: {valid}")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Run debt payoff strategy comparisons.")
    subparsers = parser.add_subparsers(dest="command", required=True)

    full_cmd = subparsers.add_parser(
        "compare",
        help="Run all four strategies and print interest savings (run_comparison_from_file)",
    )
    full_cmd.add_argument("extra", type=float, help="Extra monthly payment budget")
    full_cmd.add_argument("path", help="Path to pipe-delimited debt fixture file")

    two_cmd = subparsers.add_parser(
        "compare-two",
        help="Compare two specific strategies (compare_two)",
    )
    two_cmd.add_argument("s1", type=_parse_strategy, help="First strategy (e.g., Snowball)")
    two_cmd.add_argument("s2", type=_parse_strategy, help="Second strategy (e.g., Avalanche)")
    two_cmd.add_argument("extra", type=float, help="Extra monthly payment budget")
    two_cmd.add_argument("path", help="Path to pipe-delimited debt fixture file")

    return parser

def main(argv: list[str] | None = None) -> None:
    args = build_parser().parse_args(argv)
    if args.command == "compare":
        run_comparison_from_file(args.extra, args.path)
    elif args.command == "compare-two":
        compare_two(args.s1, args.s2, args.extra, args.path)

if __name__ == "__main__":
    main()