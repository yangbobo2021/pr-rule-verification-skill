#!/usr/bin/env python3
"""Reconcile the published E3-06 amounts independently of TLC, using decimal arithmetic."""
from decimal import Decimal, localcontext

with localcontext() as ctx:
    ctx.prec = 50
    rate = Decimal('0.10') / 365
    total = Decimal(0)
    for day in range(1, 91):
        if day in (1, 46):
            total += 10000
        total *= 1 + rate
        if day in (45, 90):
            principal = 10000 if day == 45 else 20000
            earned = total - principal
            periods = [45] if day == 45 else [90, 45]
            independent = sum(10000 * ((1 + rate) ** span - 1) for span in periods)
            assert abs(earned - independent) < Decimal('1e-40')
            assert round(earned, 2) == Decimal('124.03' if day == 45 else '373.64')
            print(f'days={day} interest={earned:.2f}')
