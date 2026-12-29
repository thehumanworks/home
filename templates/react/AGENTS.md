Use `nix develop -c <command>` for tools. Add tools in `flake.nix`.
Run `nix fmt`, `nix flake check -L` and `nix build` from the root.
After changing dependencies, update `bun.lock` and run `nix develop -c bun2nix -o bun.nix`.
Preview with `nix run` on port 3000. Use Playwright and Bombadil for UI checks.

Use Doppler through fnox. Check the project docs and `fnox env --describe --json`,
then verify access with `fnox check`. Use `fnox exec -- <command>` for credentials
or `fnox proxy run -- <command>` for proxy rules. Add `-P deploy` only when the
profile is declared and needed. Verify access read-only. Never print secrets
or assume permission to deploy.
