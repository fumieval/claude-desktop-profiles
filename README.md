# claude-desktop-profiles

Run a second Claude Desktop account (for example, a work account) next to your usual one on macOS.
Each extra profile gets its own sign-in, its own launcher, and its own Dock icon in a different color.

<img src="docs/dock.png" width="346" alt="The Dock with the regular orange Claude icon next to a blue Claude Work icon">

This is an unofficial workaround. It is not made or supported by Anthropic.

## Install

Requirements: macOS on Apple silicon, Claude Desktop in `/Applications`, and the Xcode Command Line Tools (`xcode-select --install`).

```bash
./install.sh
```

The setup asks for a profile name and an icon color. Each color in the list has a swatch next to it, and the full icon is shown before you confirm:

- In iTerm2, WezTerm, kitty and Ghostty, the icon appears in the terminal.
- In other terminals, a larger swatch appears, and `p` opens the full icon in a Quick Look window.

Running the setup again with an existing name replaces that profile's launcher and icon and keeps its sign-in.

To install without questions, for example from a script, pass the name and optionally a hue rotation in radians:

```bash
./install.sh Work            # blue icon (hue 3.4)
./install.sh Research 1.5    # green icon
```

Open the profile from Spotlight or Launchpad as "Claude Work" (or "Claude <NAME>"), and sign in with the other account.
Your regular Claude.app keeps working as before.

## Opening claude:// links in the right profile

Sign-in and MCP server authorization finish by opening a `claude://` link. The installer also sets up **Claude Link Router**, which receives these links and passes each one to a profile:

- If exactly one profile is running, the link goes to it.
- Otherwise, a dialog asks which profile should open the link.

## How it works

- **Separate sign-in.** The profile runs Claude with `--user-data-dir=~/Library/Application Support/Claude-<NAME>`, so it has its own cookies, settings and connectors.
- **Separate Dock icon.** macOS takes the Dock icon from the running app bundle. The launcher therefore runs a copy of Claude.app in `~/Applications/.claude-<name>-runtime/`. The copy is an APFS clone, so it uses almost no extra disk space. The copy has its own display name, bundle ID and tinted icon.
- **Signing.** Changing the copy breaks Anthropic's signature, so `build-runtime` signs the outer bundle again with an ad-hoc signature. The nested helpers and frameworks keep Anthropic's signatures.
- **One window per profile.** Claude does not stop a second instance from opening the same profile. The launcher checks for a running instance of its profile and brings that one to the front instead of starting another.
- **Link routing.** Claude makes itself the `claude://` handler every time it starts. The router (`~/Applications/Claude Link Router.app`, kept running by the LaunchAgent `local.claude-link-router`) takes the scheme back a few seconds after each Claude launch, and checks it every 15 seconds. The copy of Claude does not declare `claude://`, so it never takes the scheme itself; the router hands links to it through the profile's launcher.
- **Updates.** The copy does not update itself. The launcher compares the copy's version with `/Applications/Claude.app` and rebuilds the copy when they differ. If the rebuild fails, it opens the profile with the regular Claude.app, without the custom icon. The error goes to `~/Applications/.claude-<name>-runtime.log`.

## Limitations

The ad-hoc signature cannot carry the entitlements that only Anthropic's signature may carry, so `build-runtime` removes them. In the extra profile:

- Passkey and hardware-key sign-in, and Microsoft single sign-on, may not work, because their keychain access groups are removed.
- macOS may ask once whether the app may use "Claude Safe Storage" in the keychain. Choose Always Allow.
- Privacy permissions such as Screen Recording and Accessibility are granted separately for the copy.
- For a few seconds after the regular Claude starts, `claude://` links go straight to it, until the router takes the scheme back.
- Claude Code settings in `~/.claude` are shared between profiles, because they are outside the app's data folder.

A future Claude update may change something this setup depends on.

## Uninstall

Quit the profile first.

```bash
./uninstall.sh                      # removes the "Work" launcher and app copy, keeps the profile data
./uninstall.sh Work --delete-data   # also deletes the profile data, which signs that account out
```

When the last extra profile is removed, the uninstaller also removes Claude Link Router and makes the regular Claude the `claude://` handler again.

## License

MIT. See [LICENSE](LICENSE).
