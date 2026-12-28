# Building the kernel on your own Mac (self-hosted runner)

`xnu.yml` with `runner = self-hosted` runs the kernel build on your Mac instead of GitHub's: no queue,
and an M-series Mac builds XNU in minutes. The runner, its work folder, and Apple's Kernel Debug Kit
(unpacked once, about 2 GB) all live on an external drive. Nothing in the build uses `sudo`.

Needs: Xcode (already installed, in /Applications), Homebrew, an external drive formatted **APFS**
or **Mac OS Extended** (not exFAT/FAT: the build needs symlinks and Unix permissions). About 10 GB
free on that drive.

## One-time setup

1. Homebrew (skip if `brew --version` works). This one asks for your Mac password once:

   ```bash
   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
   ```

2. Xcode's first launch and license (once; asks for your password):

   ```bash
   sudo xcodebuild -license accept
   ```

3. On GitHub: the repo -> Settings -> Actions -> Runners -> **New self-hosted runner** -> macOS, ARM64.
   It shows a download command and a `./config.sh --url ... --token ...` line (the token works for
   one hour). Run those in a folder on the external drive, and add our label to the config line:

   ```bash
   mkdir -p /Volumes/YOURDRIVE/actions-runner && cd /Volumes/YOURDRIVE/actions-runner
   # (paste GitHub's curl + tar lines here)
   ./config.sh --url https://github.com/bigbigrat18/ios-guamna --token THE_TOKEN --name m4-air --labels guamna-mac --work _work --unattended
   ```

## Each time you want builds

```bash
cd /Volumes/YOURDRIVE/actions-runner && caffeinate -i ./run.sh
```

`caffeinate -i` keeps the Mac from sleeping while the runner waits. Leave that Terminal window open,
keep the drive plugged in, and plug in the charger. Ctrl-C stops it.

## Notes

- Only manual runs (`workflow_dispatch` with runner `self-hosted`) go to your Mac. No workflow in
  this repo runs on pull requests, so nobody else's code runs there.
- Another Xcode than the first one in /Applications: set the environment variable `GUAMNA_XCODE`
  (e.g. `/Applications/Xcode-16.0.app`) in the runner's `.env` file.
- CI on GitHub uses Xcode 16.0. A newer Xcode may need a patch like 0084 (iig changes); the first
  build will tell.
