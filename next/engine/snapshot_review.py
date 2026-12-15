"""Immutable inputs for shadow economy reviews; no campaign writes."""
from dataclasses import dataclass
from shadow_client import Request, MAX_U64

KINDS = frozenset(('airbase', 'outpost', 'sam', 'oil', 'factory'))

@dataclass(frozen=True)
class EconomySnapshot:
    revision: int
    earned: int
    carry: int
    old_seconds: int
    seconds: int
    base_rate: int
    owned_kinds: tuple[str, ...]  # previous verified ownership, not newly captured sites
    prices: tuple[int, ...] = ()

    def requests(self):
        numbers = (self.revision, self.earned, self.carry, self.old_seconds,
                   self.seconds, self.base_rate)
        if (not all(type(x) is int and 0 <= x <= MAX_U64 for x in numbers) or
                not self.revision or self.earned >= 10**12 or self.carry >= 600 or
                self.seconds < self.old_seconds or type(self.owned_kinds) is not tuple or
                len(self.owned_kinds) > 201 or
                not all(type(k) is str and k in KINDS for k in self.owned_kinds) or
                type(self.prices) is not tuple or len(self.prices) > 254 or
                not all(type(p) is int and 0 <= p <= MAX_U64 for p in self.prices)):
            raise ValueError('invalid immutable economy snapshot')
        count = len(self.owned_kinds)
        oil = self.owned_kinds.count('oil')
        factories = self.owned_kinds.count('factory')
        rate = (count + oil) * self.base_rate
        if rate > MAX_U64:
            raise ValueError('income rate overflow')
        discount = 10 if factories else 0
        return (Request('POLICY', self.revision, (count, oil, factories, self.base_rate)),
                Request('INCOME', self.revision, (self.earned, self.carry, self.seconds-self.old_seconds, rate)),
                *(Request('PRICE', self.revision, (p, discount)) for p in self.prices))
