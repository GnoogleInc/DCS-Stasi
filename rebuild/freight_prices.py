"""Immutable freight price editions. Old receipts retain their paid prices."""
LEGACY = {"aim120":3500,"aim9x":1500,"avenger":12000,"gbu12":1200,"humvee":8000,"infantry":1000,"mk82":500,"truck":6000}
CURRENT = 2
VERSIONS = {1: LEGACY, 2: {**LEGACY, 'gbu12': 1500}}


def prices(edition):
    if type(edition) is not int or edition not in VERSIONS:
        raise ValueError('Unknown freight pricing edition')
    return VERSIONS[edition]


def check_catalog(config):
    actual = {sku: entry['price'] for sku, entry in config['catalog'].items()}
    if actual != VERSIONS[CURRENT]:
        raise ValueError('Freight prices changed without a new price edition')


def quote(basket, edition):
    table = prices(edition)
    return sum(table[sku] * n for sku, n in basket.items())
