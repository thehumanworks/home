# Home

Standalone [Home Manager](https://github.com/nix-community/home-manager) for
`tomas`. The base tracks NixOS and Home Manager 26.11.
[Numtide](https://github.com/numtide/llm-agents.nix) supplies Codex, Claude Code
and Pi from its own pinned nixpkgs. This keeps agent releases independent and
their store paths compatible with the binary cache.

## Install

Start with Git and [Nix with flakes](https://nix.dev/install-nix). Keep the
system login shell as Zsh on macOS or Bash on Linux. Use the matching output
in each command below.

| Machine | Output |
| --- | --- |
| Apple Silicon Mac mini | `tomas` |
| Linux x86-64 | `tomas@x86_64-linux` |
| Linux ARM64 | `tomas@aarch64-linux` |

```sh
git clone https://github.com/thehumanworks/home.git ~/.config/home-manager
cd ~/.config/home-manager
```

Configure [Numtide's binary cache](https://github.com/numtide/llm-agents.nix#binary-cache)
once per machine. On multi-user Nix the daemon must trust the cache and its
signing key; accepting flake settings as a regular user cannot grant that
trust. [numtide.conf](numtide.conf) adds both without replacing existing caches
or disabling signature checks.

On macOS with Determinate Nix, review the file, then run once when no
builds are running:

```sh
sudo tee -a /etc/nix/nix.custom.conf < numtide.conf >/dev/null &&
  sudo launchctl kickstart -k system/systems.determinate.nix-daemon
```

On Linux, append `numtide.conf` to `/etc/nix/nix.custom.conf` (Determinate)
or `/etc/nix/nix.conf` (upstream) and restart the Nix daemon. For single-user
Nix, append it to `~/.config/nix/nix.conf` instead.

Check that `nix config show substituters` lists both `https://cache.nixos.org/`
and `https://cache.numtide.com`.

```sh
# Use the matching attribute from the table. This example is for macOS.
nix build '.#homeConfigurations.tomas.activationPackage'
HOME_MANAGER_BACKUP_EXT=before-hm ./result/activate
```

For example, on ARM Linux replace the build line with
`nix build '.#homeConfigurations."tomas@aarch64-linux".activationPackage'`.
Use `home-manager switch --flake '.#tomas@aarch64-linux'` for later changes.

Check the build output for copies from `https://cache.numtide.com`. If Nix
ignores the cache, check the daemon settings before a long local build.
Open a new terminal and review any `.before-hm` files. Keep credentials and
machine-specific overrides outside this checkout.

## Everyday use

On macOS, run `rebuild` from any directory to switch to the configuration in
`~/.config/home-manager`. Home Manager backs up conflicting files next to
the originals with a suffix like `.before-hm-20261229-124500`. Use
`rebuild --dry-run` to preview the switch.

Only interactive terminal sessions hand off to Fish. Explicit commands,
SSH commands, scripts and `nix develop` keep a conventional shell.
Use **Ctrl-R** for history, **Tab** for completion, **z** to jump and
**zi** for fuzzy directory selection. The prompt shows Git status and
the last failure. In Neovim use **Space f** for files, **Space /** for
project search, **Space b** for buffers and **/** within a file.

Rex and desktop apps stay native. Rex and stock tmux can use the login
shell directly. The Mac mini keeps its idle sleep assertion for remote access.
Pi gets a private npm path. The macOS XcodeBuildMCP plugin runs `npx` with
Node available only to that command. Language toolchains belong in projects.

## Logins

- Run `gh auth login` for GitHub HTTPS. Home Manager supplies the Git helper.
  Keep host aliases, key selection and GitLab settings in `~/.ssh/config`.
  On the Mac, enable the [1Password SSH agent](https://www.1password.dev/ssh/agent/)
  and use its socket as `IdentityAgent`. On a remote machine, forward an
  agent only to a trusted host.
- For [SSH commit signing](https://www.1password.dev/ssh/git-commit-signing/),
  register the public key as a **signing key** with the Git host. Put
  `user.signingkey` in `~/.gitconfig`. Test `git commit -S` in a scratch
  repository. To sign by default after the test, run
  `git config --file ~/.gitconfig commit.gpgsign true`.
- Use `codex login` with ChatGPT, `claude auth login` with a subscription
  and `/login` in Pi. Verify with `codex login status`, `claude auth status`
  and Pi's model selector. Sign in to plugins and MCP services as needed.
  The CLIs keep writable settings, OAuth sessions, trust decisions, hooks
  and local extensions. Back those up separately before moving machines.
  The flake declares model defaults, Pi model overrides and Pi packages.
- [agents.nix](agents.nix) configures the `gateway` MCP server for all three
  agents. Run `codex mcp login gateway` and `pi mcp login gateway` as needed.
  In Claude Code, open `/mcp` and select `plugin:hm:gateway`.

## Change or recover

From this directory, add new Nix files to Git before building. The Git tree
warning means the build includes uncommitted changes. To omit just that
warning for a test build, append `--option warn-dirty false` to `home-manager build`.

```sh
nix flake update llm-agents             # just the three agents
nix flake update nixpkgs home-manager   # just the stable base
nix flake check --all-systems --no-build
home-manager build --flake .#tomas
rebuild                                # macOS
```

Choose one update line. Test the new environment and commit `flake.lock`
separately for each update. To roll back immediately, run
`home-manager generations` and execute `/nix/store/…-home-manager-generation/activate`
from the last good entry. Revert the corresponding lockfile commit and
switch again to keep the next build on that revision. Keep the previous
generation until the new one works. Mutable app data has its own lifecycle.

## Add a project

For an existing repository, add a small `flake.nix` and put the project
tools in `packages`.

```nix
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  outputs = { nixpkgs, ... }: {
    devShells = nixpkgs.lib.genAttrs
      [ "aarch64-darwin" "aarch64-linux" "x86_64-linux" ]
      (system: let pkgs = nixpkgs.legacyPackages.${system}; in {
        default = pkgs.mkShell { packages = [ pkgs.shellcheck ]; };
      });
  };
}
```

```sh
git add flake.nix
nix flake lock
git add flake.lock
nix develop -c shellcheck --version
```

For automatic loading in Fish, put `use flake` in `.envrc`, review the
file and run `direnv allow`. The [project templates](templates/README.md)
include additional tooling. Keep secrets out of the dev shell.

## Project secrets

[fnox](https://fnox.jdx.dev/providers/doppler) reads named secrets from
Doppler for one command. From the project directory, use the same commands
locally and over SSH. No secret hook runs on startup or when you change
directories.

```sh
fnox env --describe --json     # names and injection policy
fnox check                     # resolve required references without printing values
fnox exec -- <command>
```

If the project defines [proxy rules](https://fnox.jdx.dev/guide/proxy),
use `fnox proxy run -- <command>` for those credentials. Keep them
`env = false` and restrict each rule to the required host, method, path
and header. The client sees a placeholder. Only run trusted project code
with access to your login.

### Declare project secrets

Start with [fnox.toml](templates/shell/fnox.toml) from any template. Set
the Doppler project and config once in the file and add only the names
the project needs. For example, to read `SERVICE_TOKEN` from `my-app/dev`,
uncomment these entries in their respective tables.

```toml
[providers.doppler]
type = "doppler"
project = "my-app"
config = "dev"

[secrets]
SERVICE_TOKEN = { provider = "doppler", value = "SERVICE_TOKEN" }
```

Commit references only. Manage values in Doppler. An ignored
`fnox.local.toml` can override older references in one checkout.
Use `fnox env --describe --json` to check the effective provider. A command
that specifies `--config` reads the named project file directly.

Give release credentials their own provider scope and
`[profiles.deploy.secrets]`. Use `fnox -P deploy check` only when that
profile exists and access is needed. Access never grants permission to deploy.

### Authentication

- **This Mac and SSH into it** use the existing Cloud KMS-encrypted login in
  `~/.config/fnox/doppler.local.toml`. The file stays outside Git and the
  Nix store. fnox 1.52+ [merges the login](https://fnox.jdx.dev/guide/config-files#merge-providers)
  with each project's `[providers.doppler]`. The login requires access to
  the KMS key through Google Application Default Credentials. Home Manager
  preserves the private file across switches. Keep a private backup.
- **On a fresh machine** use [`doppler login`](https://docs.doppler.com/docs/cli)
  once. The Mac starts with an empty local login file. No `doppler setup`
  is necessary when the project and config are in `fnox.toml`.
- **For headless jobs and Codex Cloud** give fnox a read-only
  [service token](https://docs.doppler.com/docs/service-tokens) scoped to
  the required test config through `FNOX_DOPPLER_TOKEN` or `DOPPLER_TOKEN`.
  Use an isolated runner because the Mac's configured login takes precedence
  over these variables. Home Manager and the templates strip both variables
  from `fnox exec` children. Keep tokens out of arguments, shell profiles,
  logs and Nix expressions.

Existing 1Password references and encrypted `.env` jobs remain supported.
For the latter, use `dotenvx run --strict -- <command>`.
