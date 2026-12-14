"""Native DCS F10 visibility settings for generated mission archives."""
import re

MODES={False:'optview_all',True:'optview_allies'}
VIEW=re.compile(rb'(\["optionsView"\]\s*=\s*)"[^"\r\n]*"')
FORCED=re.compile(rb'\["forcedOptions"\]\s*=\s*\{')
ROOT=re.compile(rb'\A\s*mission\s*=\s*\{')


def patch(raw,fog_of_war=False,*,mission=True):
    if type(fog_of_war) is not bool:
        raise ValueError('Invalid fog-of-war mode')
    value=MODES[fog_of_war].encode('ascii')
    field=b'["optionsView"] = "'+value+b'",'
    if mission:
        blocks=list(FORCED.finditer(raw))
        if len(blocks)>1:
            raise ValueError('Ambiguous mission forced options')
        if blocks:
            start=blocks[0].end()
            # DCS serialises forcedOptions as a flat table; preserve nested
            # unrelated data by changing only this field or inserting it.
            depth=1
            quote=False
            escaped=False
            end=start
            for end in range(start,len(raw)):
                ch=raw[end]
                if quote:
                    if escaped:
                        escaped=False
                    elif ch==92:
                        escaped=True
                    elif ch==34:
                        quote=False
                elif ch==34:
                    quote=True
                elif ch==123:
                    depth+=1
                elif ch==125:
                    depth-=1
                    if depth==0:
                        break
            if depth:
                raise ValueError('Incomplete mission forced options')
            block,n=VIEW.subn(lambda m:m[1]+b'"'+value+b'"',raw[start:end])
            if n>1:
                raise ValueError('Ambiguous mission map visibility')
            if not n:
                block=b'\n        '+field+block
            return raw[:start]+block+raw[end:]
        root=ROOT.match(raw)
        if not root:
            raise ValueError('Missing mission root')
        return raw[:root.end()]+b'\n    ["forcedOptions"] = { '+field+b' },'+raw[root.end():]
    # The archive options file may also specify the local difficulty value.
    # Change it if present; the mission forcedOptions remains authoritative.
    result,n=VIEW.subn(lambda m:m[1]+b'"'+value+b'"',raw)
    if n>1:
        raise ValueError('Ambiguous archive map visibility')
    return result
