MAINTAINER KEYS
===============

The extension PRIVATE key is intentionally NOT in this repository.
Keep `extension-private-key.pem` backed up somewhere private (a password
manager or an offline drive) — it is NOT needed to load or use the extension,
only to pack a signed .crx or self-host updates later. Never commit it.

Files kept here (safe):
- manifest-public-key.txt  -> embedded as "key" in extension/manifest.json; fixes the ID
- extension-id.txt         -> ebdldaomjcbekaelednipboagheeekoo

The .gitignore excludes *.pem so the private key can't be committed by accident.
