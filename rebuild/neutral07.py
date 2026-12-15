"""Give every prepared mission a neutral country.

DCS only exposes countries that the mission file assigns to a coalition, and the
trusted template leaves ``coalition.neutrals.country`` empty.  Without one,
``civilian_traffic.lua`` refuses to spawn ambient flights and ``site_scenery``
falls back to a belligerent speaker.  ``UN_PEACEKEEPERS`` is the neutral speaker
the runtime already prefers; its id is fixed by the installed DCS database
(``Scripts/Database/db_countries.lua``, entry 82) and matches the ids the mission
editor writes for the Blue countries.

This is a text patch on the ``mission`` member applied at host time, so older
release archives stay byte-identical and no template needs rebuilding.
"""
import hashlib

COUNTRY = 'UN_PEACEKEEPERS'
COUNTRY_ID = 82

ANCHOR = ('\t\t\t["name"] = "neutrals",\n'
          '\t\t\t["country"] = {},\n')

BLOCK = ('\t\t\t["name"] = "neutrals",\n'
         '\t\t\t["country"] = \n'
         '\t\t\t{\n'
         '\t\t\t\t[1] = \n'
         '\t\t\t\t{\n'
         '\t\t\t\t\t["name"] = "' + COUNTRY + '",\n'
         '\t\t\t\t\t["id"] = ' + str(COUNTRY_ID) + ',\n'
         '\t\t\t\t}, -- end of [1]\n'
         '\t\t\t}, -- end of ["country"]\n')


def fingerprint():
    return hashlib.sha256(('neutral-country-v1|%s|%d' % (COUNTRY, COUNTRY_ID)).encode()).hexdigest()


def patch(text):
    """Return the mission text with exactly one neutral country assigned."""
    if text.count(ANCHOR) != 1:
        raise ValueError('Neutral coalition anchor changed')
    return text.replace(ANCHOR, BLOCK)
