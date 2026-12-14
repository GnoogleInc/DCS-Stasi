"""Current native warehouse wire contract. Keep Lua and hook in sync."""
KEYS = ('aim120', 'aim9x', 'gbu12', 'mk82')


def validate_catalog(config):
    active = {sku for sku, entry in config['catalog'].items() if entry['kind'] == 'weapon'}
    if active != set(KEYS):
        raise ValueError('Native warehouse protocol and weapon catalogue differ')


def require_ready(stock):
    if not isinstance(stock, dict) or set(stock) != set(KEYS) or any(
            type(n) is not int or not 0 <= n <= 1000000 for n in stock.values()):
        raise RuntimeError('Waiting for verified native warehouse stock; freight dispatch paused.')
