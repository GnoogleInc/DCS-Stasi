# DCS-Stasi Rayak 06a47 source patch bundle

This directory contains the 06a47 Rayak campaign source changes as an 8-part Base64-encoded gzip tar archive. It is split into text parts to keep each GitHub contents upload small.

## Reassemble

From this directory, concatenate the parts in numeric order and decode:

```sh
cat patch-bundle.part01of08.b64 \
    patch-bundle.part02of08.b64 \
    patch-bundle.part03of08.b64 \
    patch-bundle.part04of08.b64 \
    patch-bundle.part05of08.b64 \
    patch-bundle.part06of08.b64 \
    patch-bundle.part07of08.b64 \
    patch-bundle.part08of08.b64 \
  > rayak-06a47-patches.tar.gz.b64

base64 -d rayak-06a47-patches.tar.gz.b64 > rayak-06a47-patches.tar.gz
sha256sum rayak-06a47-patches.tar.gz
tar -xzf rayak-06a47-patches.tar.gz
```

Expected SHA-256 of reconstructed `rayak-06a47-patches.tar.gz`:

`b3516c5dfb588100f11ae0065c7b9c0a20921b61dc5da10edc968603cb830c4f`

## Apply to the repository

These patches are based on `main` at commit `b3c1982761069b51cf5f6b7a03e68dc9704ad81579142d827d7bc8643658b88d`.

```sh
git switch -c rayak-06a47
git apply --check 01-aircraft-market-delivery.patch
git apply 01-aircraft-market-delivery.patch
git apply --check 02-loadout-economy.patch
git apply 02-loadout-economy.patch
git apply --check 03-tests-docs-config.patch
git apply 03-tests-docs-config.patch
```

Patch SHA-256:
- `01-aircraft-market-delivery.patch`: `eaaebdcfc05c71c9a65455a5ab8ce040259f8638d2866836f0189476ed712395`
- `02-loadout-economy.patch`: `7de2eaaf60007e1d2053afcd61e07f8eb5efdf71901c20334726330065630651`
- `03-tests-docs-config.patch`: `069ac0f1e2d0eed8e80a6ef737b2bb82fadc04ff3b2178728f878c34778b5da7`

The patches were applied in order to a clean checkout of the stated base commit and passed `git apply --check`.

## Scope and limitation

This bundle contains source, configuration, documentation and test changes. It does not contain the prebuilt `.miz` mission binary or the 67.8 MB full-project ZIP. Those binary artifacts could not be uploaded through the available GitHub text-file interface and must be added separately through a binary-capable release/upload path.
