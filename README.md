# bootstrap

One command to take a fresh machine to a fully configured one.

```sh
curl -fsSL https://raw.githubusercontent.com/alexguillamon/bootstrap/main/bootstrap.sh | bash
```

## What it does

1. Installs [Determinate Nix](https://install.determinate.systems/nix) if missing
2. Logs in to GitHub in your browser
3. Clones [`dotfiles`](https://github.com/alexguillamon/dotfiles) to `~/dev/personal/dotfiles`
4. Hands off to `dotfiles/install`, which applies the Nix configuration

Steps 1–3 are skipped if already done, so re-running is safe.

## Design notes

**Nothing is installed outside `/nix`.** `git` and `gh` are run ephemerally with
`nix run` and leave no permanent trace — the persistent versions arrive later
through the Nix configuration itself.

**No Xcode Command Line Tools on macOS.** The Determinate installer is a
self-contained binary, and since nixpkgs 25.05 the Apple SDK comes from nixpkgs
rather than system Xcode. Apple's `/usr/bin/git` stub — the usual trigger for the
CLT prompt — is never invoked, because git comes from Nix.

**Works when piped.** Under `curl | bash`, stdin is the script, so prompts and
browser login would otherwise break. The script reattaches to `/dev/tty`.

**The GitHub token never touches disk or `ps`.** The dotfiles repo is private, so
the clone needs credentials. The token is passed through a `chmod 700` temporary
credential helper that is deleted immediately after, rather than being embedded
in the clone URL or passed as an argument.

## Security

This is a public URL piped into a shell. Anyone who can modify this repository
can execute code on any machine you bootstrap. If that matters to you, read the
script first or pin to a tag:

```sh
curl -fsSL https://raw.githubusercontent.com/alexguillamon/bootstrap/v1/bootstrap.sh -o bootstrap.sh
less bootstrap.sh
bash bootstrap.sh
```

## Platforms

| Platform | Applied with            | Root needed |
| -------- | ----------------------- | ----------- |
| macOS    | nix-darwin              | yes         |
| Linux    | standalone Home Manager | no          |
