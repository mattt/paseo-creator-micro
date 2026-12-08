# Creator Micro for Paseo

This [Paseo](https://paseo.sh) plugin maps the Work Louder Creator Micro 2's
keys, dial, and joystick to Paseo actions and shows agent state with keypad lights.
The six top keys can navigate, select recent agents, or select workspaces.
The settings show each key's current light and action.

See the repository README for [installation and requirements](../README.md#install),
[keypad layers](../README.md#keypad-layers),
and [default bindings](../README.md#keys-and-default-bindings).
This document covers selection, action behavior, settings, and plugin development.

## How it works

The plugin's daemon code follows agents and workspaces through the Paseo SDK.
It receives inputs from the companion PaseoMicro app over a local Unix socket
and sends light updates back.
PaseoMicro owns the keypad's USB connection, opens `paseo://` agent links,
sends keyboard shortcuts, and scrolls Paseo's window.
Without the app, the plugin waits and reconnects when it starts.
When you reconnect the keypad or wake your Mac, the app restores the connection and lights.
The plugin uses the local socket and Paseo CLI without making network connections.

Apart from reading state and updating lights, actions require keypad input.
Each input uses the binding, workspace, and agent selected when it arrives.
Before a queued action runs, the plugin checks that its target still exists.
If the agent, workspace, or permission request is gone,
it skips the action instead of choosing another target.

The plugin gets its Paseo connection from the first app request or agent event.
Until then, the top keys stay dark and agent actions wait.
Opening Paseo on this Mac is enough to connect.

## Top keys and selection

**Keypad > Top keys** chooses Navigation, Recent agents, Workspaces,
Pinned workspaces, or Off.
See [Settings](../README.md#settings) for how to open the plugin settings.

### Navigation

A navigation key is dim white while it can act and off when it cannot.
Back and forward need a place in the keypad's history;
project and workspace keys need more than one project or workspace.
A disabled key does nothing, and the status says why.

Project keys open the most recently active workspace in the adjacent project
that has an agent to open.
Within that workspace, they choose the agent described under
[Workspaces](#workspaces).
Projects count only while they have a workspace that is not archived,
background, or internal.
Their name order ignores case and treats numbers numerically;
the keys wrap from the last project to the first.

The current project comes from the selected workspace,
else the last place opened with the keypad.
Without either, next project opens the first project and previous project the last.
Workspace shortcuts do not report which workspace Paseo opened,
so they do not update the keypad's selection.
See [History](#history) for what the keypad remembers.

### Recent agents

Recent agents mode assigns the six most recently active agents across workspaces.
An agent keeps its key while it stays among those six;
a new agent takes a key freed by one that drops out.
Subagents are excluded unless **Include subagents** is on.

A tap selects the agent and its workspace for subsequent actions.
The selected agent's key is brighter.
A double tap means two taps of the same key, showing the same agent,
within 0.4 seconds.
The single-tap opening option changes whether selection also opens the agent;
it does not change which agent subsequent actions use.

### Workspaces

Workspaces mode fills free keys with the most recently active eligible workspaces.
Activity is the latest of the workspace's own activity and its agents' activity.
A workspace keeps its key until it leaves the eligible set or a pin takes the key;
new activity alone does not replace it.
Archived, background, and internal workspaces are excluded.
Pinned workspaces mode shows only eligible pinned workspaces,
leaving the other keys dark.

Pressing a workspace key selects it and opens an agent in Paseo.
The plugin chooses an agent that needs input, else one that failed,
in each case the one that has waited longest.
Otherwise, it chooses the most recently active agent.
If the workspace has no eligible agent, it is selected but nothing opens.

"The selected workspace's agent" means the agent selected by a recent-agent key,
if still available in that workspace, else the agent chosen by these rules.
Stop, thinking, prompts, approve, and deny use that target when the input arrives.
Subagents cannot be targets unless **Include subagents** is on.

Without a selected workspace, these actions target the next agent that needs action
or, if none needs action, the most recently active agent.
Choosing a fallback agent does not select its workspace.
**Open selected workspace** still requires a selection.
Set **Agents > With no workspace selected** to "No agent"
to disable the fallback.

The plugin stores its selected workspace in PaseoMicro's memory.
After a plugin reload, the app returns the selection,
and the plugin restores it if the workspace is still eligible.
If PaseoMicro restarts while the plugin remains running,
the plugin sends its selection again.
Restarting both clears the selection.

### State colors

Each workspace key shows its agents' most urgent state,
excluding archived, closed, and internal agents.
The first matching state below wins:

| State        | Condition                                                                       | Default light     |
| ------------ | ------------------------------------------------------------------------------- | ----------------- |
| Failed       | An agent has `error` status or an unread failed turn                            | Red               |
| Needs input  | A pending permission request, question, or plan, or unread permission attention | Yellow, breathing |
| Running      | An agent is running or starting                                                 | Blue              |
| Done         | An agent has an unread finished turn                                            | Green             |
| Idle         | None of these, including a workspace without agents                             | Off               |
| No workspace | No workspace is assigned to the key                                             | Off               |

For example, a failed agent takes priority over one that needs permission.
Green means an unread result, not every finished agent.
Reading the result clears that indication.

By default, a subagent contributes only a running or idle state:
its failures, requests, and results do not make the key red, yellow, or green.
**Include subagents** makes them count like other agents.
Paseo identifies the parent through the `paseo.parent-agent-id` label,
shown as `ParentAgentId` by `paseo agent inspect`.

The selected workspace's key is brighter.
If its state light would be off, it shows dim white instead.
Recent-agent keys use the same colors for their individual agents.
Every state color, effect, and brightness can be changed in **Lights**.

## Actions

The [default bindings](../README.md#keys-and-default-bindings) cover navigation,
new agents, dictation, submit, scrolling, and the joystick.
Inputs can be reassigned in settings.
The following details apply to custom bindings as well.

### Permissions and agent actions

Approve and deny use the target agent's first pending request,
else the oldest pending request across eligible agents.
They select that agent's workspace.
If the request is a question, they open the agent so you can answer it.
A request that disappears before execution is skipped.

Other actions available for assignment include:

| Action                                           | Behavior                                                                                                                                      |
| ------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Open next workspace that needs input             | Orders waiting workspaces by how long their agents have waited, moves after the selected workspace, and opens the longest-waiting agent there |
| Stop agent                                       | Interrupts the target agent's turn with `paseo stop`                                                                                          |
| More thinking, less thinking                     | Changes the target agent's thinking option with `paseo agent update --thinking`                                                               |
| Toggle voice mode                                | Sends Cmd+Shift+D to turn Paseo's spoken answers on or off                                                                                    |
| Focus the composer                               | Sends Cmd+L to focus the open agent's composer                                                                                                |
| Select next workspace, select previous workspace | Selects the next or previous occupied workspace key, wrapping around, without opening it                                                      |
| Open selected workspace                          | Opens the selected workspace's agent                                                                                                          |
| Send prompt                                      | Sends the configured text to the target agent; a running agent receives it as steering                                                        |
| Nothing                                          | Leaves the input inactive                                                                                                                     |

An empty prompt does nothing.
When no workspace needs input, the corresponding action does nothing
and reports "No workspace needs input".

### Next agent that needs action

An agent needs action if it needs input, has failed, or has an unread result.
The action can open agents from workspaces that have no keypad key.
Waiting time comes from Paseo's attention time,
else the first time the plugin saw a pending request,
else the agent's latest activity.

The [default binding guide](../README.md#keys-and-default-bindings)
describes the order and lights.
The plugin also tracks which agents it opened in the current round:

- It skips the agent last opened by any keypad action while another needs action.
  If only that agent needs action, it opens it again and reports that fact.
- An agent leaves the round when it no longer needs action.
  A new request or newer result makes an agent count as new.
- After every waiting agent has been visited, another round starts.
  Opening an agent need not clear its request for the cycle to continue.

### History

History records agents opened with top keys, project keys,
**Open selected workspace**, **Open next workspace that needs input**,
**Open next agent that needs action**, or a question opened by approve or deny.
Going back preserves forward history;
opening a new place after going back discards it.

If a recorded agent is gone, history opens the workspace's most relevant agent.
It skips places whose workspaces are archived or have no eligible agents.
History starts empty when the plugin starts.
It keeps up to 50 places opened with the keypad.
Paseo 0.13 doesn't report the window's workspace to plugins,
so workspace shortcuts don't update history.

### Dictation and scrolling

A push-to-talk release does nothing if its press was missed or failed,
or if Submit already stopped dictation.
Inputs without a release, such as dial turns, toggle dictation.
The dial click acts on release, so binding it to push to talk also toggles dictation.
No input toggles voice mode by default.

Grouped keys use the first key's binding,
from the first switch closing to the last switch opening.
Under **Advanced > Double-wide keycaps**, turn on a pair of neighboring keys
to join them under one keycap, or turn it off to separate them.
The `keyGroups` setting stores these groups.

Plain and fast scroll steps that arrive while a scroll waits
combine into that scroll, up to 100 lines.
PaseoMicro scrolls the frontmost Paseo window at the configured position,
40% from the top by default.
The click's bounded jump uses a 1,000-line burst.
Clicks during a pending jump are ignored.
Upward bursts caused Paseo's conversation list to crash and have no default binding.
See [default bindings](../README.md#keys-and-default-bindings) for step sizes.

### Thinking levels

A thinking change shows a meter on the six top keys for about 1.5 seconds.
The number of lit keys represents the level among the model's options:
six options light one more key per step, while three options light two.
At either end, another step shows the meter without changing the level.

If the model is unknown, has no thinking options, or the CLI command fails,
the keys flash the failure light, red by default, for about 0.6 seconds.
Waiting steps in the same direction for the same agent combine into one
`paseo agent update` command, stopping at the end of the available options.
A step in the opposite direction starts a separate change.
While Paseo's snapshot catches up, each change starts from the option
that the keypad last set.

Thinking options come from the provider's model list.
The plugin tries the runtime model name first, then the configured model name.
For each name, it looks for an exact ID, then an alias.
If the name contains only letters, it next tries the first model in provider order
whose ID is `<provider>-<name>` or starts with `<provider>-<name>-`.
When neither name is present, it uses the provider's default model.
If no model matches, the change fails and reports the error.
Paseo has no supported plugin API to change an existing agent's model or fork it.

### Radial menu and joystick prompts

PaseoMicro draws the ring over the middle of Paseo's front window,
or the main screen when Paseo has no window, without taking focus.
The choice nearest the stick's direction grows;
it fills with color when the stick is far enough out to select it.
Releasing before that point cancels the choice.
After cancellation, returning the stick to the center selects nothing.
PaseoMicro intercepts Escape while the ring is visible,
so it does not reach Paseo and interrupt the agent.

The ring's center names the target agent.
A choice that cannot act is dimmed and does nothing.
Back and Forward require history; Stop requires a running target;
agent actions require an agent.
Approve and Deny in the radial menu require that target's own pending request
and never answer another agent's request.
Actions are checked again before execution.

Under **Joystick**, select a choice in the ring to edit its icon,
label, color, action, and prompt, or to turn the menu off.
Icons come from the supplied SF Symbols list.
Clockwise from up, the defaults are Back, Test, Continue, Commit, Forward,
Review, Stop, and Summary.
See the [default binding guide](../README.md#keys-and-default-bindings)
for selection gestures.
The default prompt text is:

| Choice   | Prompt                                         |
| -------- | ---------------------------------------------- |
| Test     | "Run the tests and fix any failures"           |
| Continue | "Continue"                                     |
| Commit   | "Commit this work"                             |
| Review   | "Review your diff for bugs"                    |
| Summary  | "Summarize where things stand and what's left" |

While the radial menu is on, the four directional prompt bindings remain stored
but do not fire.
These prompts start empty.
With the menu off, a direction sends its prompt once when the stick passes
60% of its travel.
It can fire again after the stick returns to the center.
The plugin reads direction from the angle.

Input layers can supply angle events (`kb.radial`) or cardinal sector codes:
`AG15` down, `AG16` left, `AG17` up, and `AG18` right.
Paseo Micro recognizes input layers by the `KV_OAI_` codes in `keymap.json`.
On other layers it shows a warning and you can't control Paseo.
For hardware and firmware restrictions, see
[keypad layers](../README.md#keypad-layers).

## Settings

The repository README explains [how to open the settings](../README.md#settings).
They are grouped as follows:

| Group                   | Controls                                                                                                                         |
| ----------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| Keypad                  | Plain status, and a numbered picture of the keypad whose parts highlight their rows below                                        |
| Keys 1 to 6             | Top-key mode, single-tap opening, what each top key shows now, and Unpin                                                         |
| Keys 7 to 13            | Each keycap's action and prompt                                                                                                  |
| Dial                    | The action of each turn, held turn, and click                                                                                    |
| Joystick                | The radial menu and its choices, or each direction's action                                                                      |
| Lights                  | Underglow, selection brightness, and one editor for the style of each state, navigation, key backlight, meter, and failure light |
| Agents                  | The target used without a selected workspace, and subagent inclusion                                                             |
| Scrolling and dictation | Normal and fast lines per step, Return on release, and the delay after dictation stops                                           |
| Advanced                | Collapsed: double-wide keycaps, action-key lights, scroll position, default actions, connection settings, and keypad details     |

**Underglow** can show the next agent that needs action,
light yellow while any agent needs input, or stay off.
Each action key can show the next agent's state or use the general key backlight;
individual key lights depend on the input layer.
The thinking meter has separate styles for lit and unlit keys.
The failure flash has its own style.

The connection settings are under **Advanced**.
**Paseo Micro address** is the path of the app's socket,
by default `~/Library/Application Support/PaseoMicro/bridge.sock`.
If you start the app with `PASEO_MICRO_BRIDGE_SOCKET` set, enter the same path there.
Unless you set **Paseo command-line tool**, the plugin looks for `paseo` on `PATH`,
then at `/Applications/Paseo.app/Contents/Resources/bin/paseo`.

### Saved settings

New installs use settings version 14.
Version 13 settings migrate to navigation on the top keys.
Unchanged bindings on keys 8 to 10 (`ACT07`–`ACT09`) become approve, deny, and new agent,
and unchanged radial Approve and Deny choices become Back and Forward.
Custom bindings and radial choices are retained.

Earlier versions migrate in sequence before reaching version 14.
For users with older saved settings, these are the changes at each step:

- **12 to 13** enables the fallback target: the next agent that needs action,
  else the most recently active agent.
  Other settings remain unchanged.
- **10 and 11 to 12** remove final periods from unchanged default radial prompts.
  Custom prompts keep their punctuation.
- **9 to 10** enables the radial menu with its default choices.
  The four directional bindings and their prompts remain stored
  and work again when the menu is off.
- **8 to 9** changes every "jump to the bottom, then the top" binding
  to "jump to the bottom", including bindings you assigned yourself.
  Other settings remain unchanged.
- **7 to 8** makes an enabled underglow show the next agent that needs action;
  a disabled underglow stays off.
  Its previous style remains available for "While any agent needs input".
  The action-key lights take their defaults.
- **6 to 7** changes unchanged dial defaults:
  held turns scroll fast instead of changing thinking,
  and the click jumps instead of focusing the composer.
  Custom bindings remain, and fast scrolling takes its default line count.
- **5 to 6** keeps existing settings and starts **Include subagents** off.
- **4 to 5** changes unchanged dial and joystick defaults:
  turns scroll, the click focuses the composer,
  and joystick directions send prompts that start empty.
  Custom bindings remain.
  Held turns, scroll settings, and meter lights take their defaults.
- **3 to 4** changes unchanged defaults so that key 7 (`ACT06`) opens the next agent
  that needs action and key 13 (`ACT12`) submits.
  Custom bindings remain, except "Open next unread agent"
  becomes "Open next agent that needs action".
- **2 to 3** changes unchanged defaults to workspace navigation,
  joins keys 11 and 12 (`ACT10` and `ACT11`) for push to talk,
  and assigns key 13 (`ACT12`) to voice mode.
  Custom bindings remain, and the two switches become one keycap.
- **1 to 2** drops agent pins and old state colors.
  Agent-selection bindings become workspace-selection bindings;
  the ambient switch and brightness become underglow settings.
  The remaining bindings, selected-key brightness, other-key light,
  push-to-talk settings, and connection settings are kept.

The later migrations still apply after each of these steps;
an intermediate binding is not necessarily the final binding.
See `migrateSettings` in [shared/settings.ts](shared/settings.ts)
for the complete rules.

Unreadable or invalid settings disable actions rather than silently loading defaults.
The settings screen, sidebar footer, and plugin logs report the error.
Fix or reset the stored settings to restore actions.

### Commands and status

Use Command Center to pin or unpin a workspace on keys 1–6,
or use `/keypad-pin-workspace <1-6>` and `/keypad-unpin-workspace` in the composer.
Pins apply to Workspaces and Pinned workspaces modes.
**Creator Micro: unpin all keys** clears all pins.
**Creator Micro: reconnect to Paseo Micro** reconnects immediately,
replacing a connection that is still waiting for PaseoMicro to answer.

The sidebar footer uses Paseo's words for the state of the agent that key 7 opens next,
such as "Needs input",
with a dot in that state's light color, or says "Keypad ready".
It dims when the keypad isn't working.
Click it to open a modal with that agent's name, a live picture of the keypad,
a numbered list of what each key does, the top-key mode, the underglow,
and a button that opens these settings.

## Development

The plugin follows the `paseo plugin init` layout:

| Path                          | Purpose                                 |
| ----------------------------- | --------------------------------------- |
| `index.client.tsx`, `client/` | Code that runs in the Paseo app         |
| `index.server.ts`, `server/`  | Code that runs in the daemon            |
| `shared/`                     | Settings and RPC contracts used by both |
| `test/`                       | Plugin tests                            |
| `scripts/fake-bridge.ts`      | Fake PaseoMicro app                     |

Use the Node.js version in the root `mise.toml`.
See [repository development](../README.md#development)
for dependency installation, checks, local plugin installation, and reload commands.
To inspect plugin logs, run `paseo plugin logs creator-micro`.

To work without a keypad, change to `Plugin/` and start the fake app:

```sh
npm run fake-bridge
```

It serves the default socket and accepts inputs such as
`tap 3`, `cw`, `hold`, or `press 10`.
From the repository root, `mise run fake-bridge:plugin` starts the same tool.
The fake app refuses to start while PaseoMicro already serves the socket.
Its inputs run real actions in your Paseo daemon.

To see the settings screen and the sidebar without Paseo,
run `mise run preview:plugin` from the repository root
and open <http://127.0.0.1:5288/>.
The development harness in
[`Tools/plugin-harness/`](../Tools/plugin-harness/) serves them.

It renders the plugin's client components with made-up data
and stand-ins for Paseo's settings components, which only approximate Paseo's look.
Query parameters choose the theme (`theme=light`), the top-key mode (`mode=workspaces`),
the status (`state=waiting`, `disconnected`, or `layer`), the radial menu (`radial=off`),
and parts to press (`click=Dial`).
It connects to nothing and lives outside `Plugin/`, so the plugin does not ship it.
Run `npm ci` in `Plugin/` first; the harness uses the plugin's React.

[bridge-protocol.ts](server/bridge-protocol.ts) and
[BridgeProtocol.swift](../Sources/PaseoMicroCore/BridgeProtocol.swift)
define version 1 of the bridge protocol.
It uses newline-delimited JSON.
Firmware codes, bridge messages, MCP, and logs count keys from 0.
For example, key 7 is `ACT06`.
