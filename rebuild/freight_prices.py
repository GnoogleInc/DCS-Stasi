"""Immutable freight price editions. Old receipts retain their paid prices."""
LEGACY = {"aim120":3500,"aim9x":1500,"avenger":12000,"gbu12":1200,"humvee":8000,"infantry":1000,"mk82":500,"truck":6000}
CURRENT = 9
EDITION_2 = {**LEGACY, 'gbu12': 1500}
EDITION_3 = {**EDITION_2, **{"w_betab_500":500,"w_fab_100sv":250,"fab500":500,"fab250m62":500,"fab250m54tu":500,"w_gbu_10":1500,"w_gbu_16":1500,"w_gbu_24":1500,"w_gbu_31":2000,"w_gbu_38":2000,"w_gbu_54_v_1b":2000,"w_kab_500kr":1500,"w_mk_81":250,"mk82air":500,"w_mk_83":500,"mk84":900,"ofab100":250,"hellfire":3000,"w_agm_65a":3000,"w_agm_65b":3000,"agm65d":3000,"w_agm_65g":3000,"w_aim_120":2000,"w_aim_7":2000,"aim9m":750,"w_aim_9l":750,"shturm":3000,"w_p_27p":2000,"w_p_27pe":3500,"w_p_27t":2000,"w_p_27te":3500,"r73":1500,"r13m":750,"w_r_13m1":750,"r3r":750,"r3s":400,"r60":400,"w_s_25l":3000,"vikhr":3000,"w_x_25ml":3000,"w_x_25mp":3000,"w_x_29l":3000,"w_x_29t":3000,"s8ofp2":15,"hydra151":15,"hydra229":15}}
EDITION_4 = {**EDITION_3, 'supplies': 100}
EDITION_5 = {**EDITION_4, 'w_aim_9j': 750, 'w_mk_82snakeye': 500}
# Edition 6 adds fixed, append-only SKU ranges with game balance prices.
# These are fictional freight classes. Never renumber an issued SKU.
EDITION_6 = {
    **EDITION_5,
    **{f'z6b{i:03d}': 1000 for i in range(1, 52)},
    **{f'z6m{i:03d}': 2000 for i in range(1, 59)},
    **{f'z6r{i:03d}': 15 for i in range(1, 24)},
}
# Additional simulator resource IDs from the archived Syria 0.28 and
# Pretense 1.7.2 missions. No aircraft assignments inferred from resource IDs.
EDITION_7 = {
    **EDITION_6,
    **{f'z7b{i:03d}': 1000 for i in range(1, 84)},
    **{f'z7m{i:03d}': 2000 for i in range(1, 92)},
    **{f'z7r{i:03d}': 15 for i in range(1, 51)},
}
# Public simulator definitions: provisional game freight classes; immutable SKU ranges.
EDITION_8 = {
    **EDITION_7,
    **{f'z8b{i:03d}': 1000 for i in range(1, 22)},
    **{f'z8j{i:03d}': 500 for i in range(1, 4)},
    **{f'z8m{i:03d}': 2000 for i in range(1, 30)},
    **{f'z8r{i:03d}': 15 for i in range(1, 13)},
    **{f'z8t{i:03d}': 2000 for i in range(1, 6)},
}
EDITION_9 = {
    **EDITION_8,
    'z9b001': 15,
    'z9b002': 400,
    'z9b003': 50,
    'z9b004': 1000,
    'z9b005': 1800,
    'z9m001': 2000,
}
VERSIONS = {1: LEGACY, 2: EDITION_2, 3: EDITION_3, 4: EDITION_4, 5: EDITION_5, 6: EDITION_6, 7: EDITION_7, 8: EDITION_8, 9: EDITION_9}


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
    if not set(basket)<=set(table):
        raise ValueError('Item did not exist in this pricing edition')
    return sum(table[sku] * n for sku, n in basket.items())
