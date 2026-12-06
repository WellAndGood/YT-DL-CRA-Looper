# Publishing to GitHub (private repo)

This folder is ready to push. The extension private key has been removed and
`*.pem` is git-ignored so it can't be committed by accident.

## First push

```bash
cd ClipLooper-git
git init
git add .
git commit -m "Clip Looper: initial import"
git branch -M main
# create an EMPTY private repo on github.com first (no README), then:
git remote add origin https://github.com/<you>/clip-looper.git
git push -u origin main
```

## Sharing privately
Add collaborators under the repo's **Settings → Collaborators** (they each need
a GitHub account). Private repos have no anonymous share link; for non-GitHub
people, attach the zip or a built installer to a **Release** instead.

## If push protection blocks you
That means a secret (likely a `.pem`) slipped in. Remove it, ensure `.gitignore`
covers it, and re-commit. If it's already in history, use
`git rm --cached <file>` and consider `git filter-repo` to purge it.

## Notes
- `native-host/host.exe` and `dist/ClipLooper-Setup.exe` are committed for
  convenience. To keep binaries out of git history, uncomment those lines in
  `.gitignore` and publish them as **Release** assets instead.
- `yt-dlp.exe` / `ffmpeg.exe` are never committed — they're downloaded at
  install time by `fetch-deps.ps1`.
- Consider adding a `LICENSE` file (e.g. MIT) if you want to set reuse terms.
  No license = "all rights reserved" by default, which is fine for a private repo.
