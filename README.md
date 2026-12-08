# Paseo Micro

<img alt="A Work Louder Creator Micro 2 keypad with a teal light around its edge and one frosted key glowing green" src=".github/paseo-micro-keypad.jpg" />

Paseo Micro connects your
[Work Louder Creator Micro 2](https://www.worklouder.cc/creator-micro-2) keypad
to [Paseo](https://paseo.sh).
The light around the keypad tells you when an agent needs your attention.
Press key 7 to open that agent, then use the keypad to approve a request,
dictate a reply, or scroll through the conversation.

## Install

You'll need a Mac running macOS 15 or later, a Creator Micro 2 connected over USB,
and [Paseo 0.13.0 or later](Plugin/paseo-plugin.json) with plugins enabled.
You'll install a menu bar app and a [Paseo plugin](Plugin/).

You build the app yourself, so you'll also need:

- Xcode 26 or later, with Swift 6.2 or later, selected as the active developer tools.
  The Command Line Tools alone won't work, because the build uses Xcode's `actool`.
- An Apple Development certificate in your keychain.
- [mise](https://mise.jdx.dev/), for the repository's tasks and Node.js version.

Clone the repository and install its tools:

```sh
git clone https://github.com/mattt/paseo-creator-micro.git
cd paseo-creator-micro
mise install
```

Find the full name of your signing certificate:

```sh
security find-identity -v -p codesigning
```

Set `PASEO_MICRO_SIGNING_IDENTITY` to that name in your shell,
or in `mise.local.toml`, which Git ignores:

```toml
[env]
PASEO_MICRO_SIGNING_IDENTITY = "<your Apple Development certificate name>"
```

Use the same certificate for every build, so that macOS keeps the app's permissions.

Then build and install the app:

```sh
mise run install:app
```

The command quits any running copy, replaces `/Applications/Paseo Micro.app`, and opens it.

The app turns on **Launch at Login** the first time it runs from an Applications folder;
you can turn it off in the app's menu.
If macOS asks, approve the app in **System Settings > General > Login Items & Extensions**.

In **System Settings > Privacy & Security > Accessibility**, turn on **Paseo Micro**
so the keypad can send shortcuts, scroll, and close the radial menu with Escape.
If the app's menu says Escape needs **Input Monitoring**, turn that on too.

Install the plugin:

```sh
paseo plugin add git:mattt/paseo-creator-micro:Plugin
```

In Paseo, open **Settings > Plugins > Creator Micro > Keypad**
to connect the plugin to the daemon.
Quit the ChatGPT app, so that it doesn't act on the same key presses.

## Keypad layers

Put the keypad on its stock "ChatGPT" layer (layer 4)
to use the keys, the dial, and the light around the keypad (the underglow).

**The joystick radial menu and key 7's own light need a custom keypad layer 2.**
The stock layer 4 sends no joystick events on firmware 0.6.3,
and there's no supported tool to set up the custom layer.
Writing a keymap can leave the keypad needing a reflash,
and Work Louder's Input app may rewrite a custom layer.
Paseo Micro never writes the keypad's files.

## Keys and default bindings

The plugin numbers the keys from 1 to 13.
Keys 11 and 12 share a double-wide keycap.

```text
       [1] [2]
   [3] [4] [5] [6]
   [7] [8] [9] [10]
     [ 11–12 ] [13]
```

The firmware's codes for the keys count from 0.

| Input | Default action |
| --- | --- |
| Key 1, `AG00` | Back through agents opened with the keypad |
| Key 2, `AG01` | Forward through that history |
| Key 3, `AG02` | Previous project |
| Key 4, `AG03` | Previous workspace (`Cmd+[`) |
| Key 5, `AG04` | Next workspace (`Cmd+]`) |
| Key 6, `AG05` | Next project |
| Key 7, `ACT06` or `AG06` | Open the next agent that needs action |
| Key 8, `ACT07` | Approve a permission request |
| Key 9, `ACT08` | Deny a permission request |
| Key 10, `ACT09` | Start a new agent (`Cmd+O`) |
| Keys 11–12, `ACT10` and `ACT11` | Push to talk, as one double-wide keycap |
| Key 13, `ACT12` | Submit |
| Dial clockwise / counterclockwise | Scroll down / up, 3 lines per step |
| Held dial clockwise / counterclockwise | Scroll down / up, 15 lines per step |
| Dial click | Jump to the bottom of the conversation |
| Joystick | Radial menu, on the custom layer |

Key 7 cycles through the agents that need action, longest waiting first,
and opens each one once before it starts over.
By default, the underglow shows the next agent's state:

| <img alt="The keypad with a green light around its edge" src=".github/keypad-unread.png" width="180" /> | <img alt="The keypad with a yellow light around its edge" src=".github/keypad-needs-input.png" width="180" /> | <img alt="The keypad with a red light around its edge" src=".github/keypad-failed.png" width="180" /> | <img alt="The keypad with no light around its edge" src=".github/keypad-idle.png" width="180" /> |
| :---: | :---: | :---: | :---: |
| Unread result | Needs input (breathing) | Failed | Nothing needs action |

On the custom layer, key 7 shows the same colors.
Subagents are left out unless you turn on **Include subagents**.

Hold the double-wide key to dictate (`Cmd+D`), and release it to stop.
Turn on **Send dictation on release** to have the keypad send Return when you let go.
Key 13 stops dictation before it sends Return.

On the custom layer, push the joystick toward a choice in the radial menu
and let it spring back to select it.
Guide the stick slowly back to the center to cancel.
Escape, a keypad key, or a dial press also cancels, without running another action.

## Settings

Open **Settings > Plugins > Creator Micro** in Paseo,
or choose **Creator Micro: open keypad settings** in Command Center.

The top six keys start in Navigation mode.
You can switch them to Recent agents, Workspaces, or Pinned workspaces, or turn them off.
In Recent agents mode, a tap selects an agent and a double tap opens it,
unless you turn on **Open on a single tap**.

You can also change what the other keys, the dial, and the joystick do.
If your keycaps differ, change the pairs under **Advanced > Double-wide keycaps**.
The [plugin README](Plugin/README.md) describes every action, light, and setting.

## MCP

The app also serves MCP over Streamable HTTP at `http://127.0.0.1:7655/mcp`,
to clients on your Mac only.
An MCP client can read the keypad's state, set or clear its lights,
and wait for the next key, dial, or joystick input.
Lights set this way aren't saved in the keypad's files.

The app also includes `micro`, a command for reading the keypad and setting its lights from a terminal:

```sh
"/Applications/Paseo Micro.app/Contents/MacOS/micro" help
```

## Troubleshooting

- **The keys do nothing.**
  Check in the app's menu that the keypad is connected,
  and that it's on the [stock or custom layer](#keypad-layers).
  Then open the plugin's settings in Paseo and check the sidebar footer for errors.
  Invalid settings disable actions until you fix or reset them.
- **The lights stop updating.**
  Hold Option with the app's menu open and read the Lighting row.
  Paseo Micro pauses its lights on the "ChatGPT" layer while the ChatGPT app runs,
  so quit ChatGPT.
  If key 7 stays dark or the joystick does nothing,
  check the [keypad layer](#keypad-layers).
- **Shortcuts or scrolling don't work.**
  Check the Accessibility permission for Paseo Micro.
  If it's already on, turn it off and on again.
  If the dial scrolls the wrong part of Paseo's window,
  change **Scroll point** under **Advanced** in the plugin's settings.
  If Escape doesn't close the radial menu,
  look for an Input Monitoring warning in the app's menu.
- **The bridge or MCP server won't start.**
  Hold Option with the app's menu open to see the error under Details.
  Check for another running copy of the app, or a port that's in use.

## Development

Run `mise run check` before each commit.
If your shell selects another Swift toolchain,
switch to Xcode's compiler and matching SDK first.
Document every public Swift symbol.

Paseo compiles the TypeScript plugin, so there's no build step.
Install its development dependencies with `mise run install:plugin`.
To install and reload your local copy, run these from the repository root:

```sh
paseo plugin install "$PWD/Plugin"
paseo plugin reload creator-micro
```

The tests use an emulated keypad, temporary sockets, and system-chosen ports.
To try the app without a keypad, run `PASEO_MICRO_EMULATED=1 mise run run:app`
and use the keys, dial, and joystick in the app's menu.
To change the MCP port, set `PASEO_MICRO_MCP_PORT` the same way,
or the `mcpPort` user default.
See [plugin development](Plugin/README.md#development) for the fake bridge and logs.

Hardware tests are opt-in: `PASEO_MICRO_HARDWARE=1 mise run test:swift`.
They use read-only calls and lighting previews.
Only one program at a time may write to the keypad's vendor HID interface,
so don't run them while another program does.
Keep file access in `KeypadClient` limited to `fs.list` and `fs.read`,
because writing or deleting the keypad's files can leave it unusable until it's reflashed.

## Acknowledgments

[micro-manager](https://github.com/schacon/micro-manager)
and [creator-micro-kit](https://github.com/00cyre/creator-micro-kit)
document the keypad's USB HID protocol.

## License

MIT. See [LICENSE.md](LICENSE.md).
