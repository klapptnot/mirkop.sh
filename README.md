# mirkop

A pure-bash script. No fluff. (This parenthetical is itself the tagline, recursively.)

`mirkop` is a shell prompt engine that compiles a YAML config into a flat bash
script ahead of time, so your prompt renders in **under 2ms** instead of
spawning a binary (or re-parsing a config) on every single render. No
subshells for styling, no external interpreter, no TOML.

Built because `starship` runs a compiled binary on every prompt render. Not that the
speed itself bothered me (it's not slow enough to notice), but it bugged me that those
cycles go to waiting on processes and I/O instead of being used efficiently. I was also
anxious about PID races (unlikely tho, see below).

<details>
<summary>why PID races, specifically</summary>

`starship` spawns a one-shot process on every single prompt render, and each one just
takes a PID and discards it again a moment later. On a box with a month of uptime,
that adds up: it's not that starship's own PID getting reused matters (nothing's
watching it), it's that constantly burning through PIDs speeds up how fast the whole
space wraps around (`/proc/sys/kernel/pid_max` is finite), which raises the odds that
some *other*, longer-lived process's old PID gets handed out again sooner than it
otherwise would. Any `pidfile` + `kill -0 $pid` liveness check elsewhere on the system
can't tell a recycled PID from the process it used to belong to. Realistically unlikely
to bite anything here, no pidfile involved at all, but it's the kind of thing that once
you notice it you can't stop noticing it.

</details>

```console
~/r/anvil❯                                                          06:08 PM
 c23 ari ◆ love ~/r/anvil❯             main +322/-55 ~9 ✓2 2…2 ≡1 󰁽 46 ⏱ --

inside ~/repos/anvil
timeit 1000 --mirkop-full-prompt
took    1s856ms412us
average 1ms856us
```

```console
~❯  printf 'Hiii!\n'                          06:08 PM
Hiii!
ari ◆ love ~❯                             󰁽 46 ⏱ 157us

inside ~
timeit 1000 --mirkop-full-prompt
took    1s464ms505us
average 1ms464us
```

For comparison, an earlier version of this same feature set resolved at
runtime instead of compiling ahead of time. Same modules, same config, same
machine:

```console
inside ~
took    12s980ms130us
average 12ms980us

inside ~/repos/anvil
took    27s652ms797us
average 27ms652us
```

(Peaked at ~50ms sometimes. Unbearable.)

Compiling the YAML into flat bash removes most of the if branches and lays the
whole config structure out linearly in the script; so the prompt gets built
straight from what the YAML says, instead of parsing it at runtime.

## Why "mirkop"

No idea. The `p` is for "prompt" (Mirko Prompt). "Mirko" itself has no
meaning I can recall or justify. It bothers me slightly.

## Requirements

Pure bash builtins only. No external commands except `git` (for the git
module) and `ls` (only inside `mls`, see below) which is not even part of
the prompt. Minimum bash version depends on which features you use:

| You want... | Minimum bash |
|---|---|
| Anything at all | 4.2 |
| Jobs module (uses `${var@P}`) | 4.4 |
| Duration / timing (uses `EPOCHREALTIME`) | 5.0 |

## Install

1. Grab the compiler script (`mirkop.sh` or whatever you name it) and put it
   wherever you want. On first run, it will download `yaml.sh` (also mine,
   not a third-party dependency) next to itself. That's the whole install.
2. Write a YAML config (see below), then wire it into your `.bashrc`:

```bash
# Regenerate the compiled prompt only if the YAML config changed
if [[ ~/.config/mirkop.yaml -nt ~/.cache/mirkop-prompt.sh ]]; then
  printf 'Regenerating prompt...\n'
  bash ~/path-to-mirkop.sh ~/.config/mirkop.yaml ~/.cache/mirkop-prompt.sh
fi

source ~/.cache/mirkop-prompt.sh
PROMPT_COMMAND=('mirkop-init') # REQUIRED: starts the prompt once bash is ready to show one
```

That's it. Edit the YAML, open a new shell (or `source` again), and it
recompiles automatically because the `-nt` check catches the change. You can
also run the compiler manually while iterating:

```bash
~/path-to-mirkop.sh ~/.config/mirkop.yaml ~/.cache/mirkop-prompt.sh
```

## Config

The YAML supports **indentation style only**; no flow style (`{...}` /
`[...]` inline), no multi-document files. This is on purpose: the YAML
parser (`yaml.sh`) is also pure bash builtins, and supporting the full YAML
spec would mean giving up either speed or the "no external command" rule.

A minimal config looks like this:

```yaml
prompt:
  indicator:
    root: '#'
    default: '❯'

  left: '{&user}{$USER}{&} {!pwd}'
  right: '{!time}'
  tint: with violet?

modules:
  pwd:
    style: pwd
    format: '{pwd.trunc}'

  time:
    kind: date
    format: '{&time}%H:%M{&}'

styles:
  user:
    fg: '#cdb4f5'
  pwd:
    fg: ch:light # light variant of tint based on PWD string
    attr: bold
  time:
    fg: '#a8d8f0'
```

- `{!module_name}` invokes a module.
- `{&style_name}...{&}` opens and closes a style scope.
- `{?field}` conditionally renders based on a field being present/non-zero.
  You can put `:<prefix>` after the field name, and that prefix is prepended
  to the value; e.g. with `jobs` (background job count) and 3 jobs running,
  `{?jobs:~}` expands to `~3`, while plain `{?jobs}` expands to `3`. Either
  way, it only expands at all if `jobs > 0`.
- `{$<bash>}` expands to `${<bash>}`, giving you full access to your own
  bash variables and expansions:
  - `{$NAME}` → `${NAME}`
  - `{$PWD##*/}` → `${PWD##*/}`
  - `{$ whoami;}` → `${ whoami;}`; normal bash 5.3+ `${ cmd;}`
  - `{$|printf -v REPLY 'AAAA';}` → same idea, bash 5.3+ `${|cmd;}`
- Every module needs a `format`, **except** the `at` (locality) module,
  which uses `local` / `remote` strings instead.
- `kind` on a module unlocks extra placeholder fields specific to that kind
  (e.g. `date` gives you strftime-style fields, `env` gives you exec output,
  `git` gives you branch/ahead/behind/etc).

**Full field reference is a TODO.** Honestly, the better answer is: read the
source. This script runs unsupervised in your shell on every prompt, you
should be reading it before trusting it regardless of how good the docs are.
Good docs are a *not* a substitute for knowing what's executing in your machine.

## Extras

Three bonus commands ship alongside the prompt compiler itself:

- **`timeit [n] <command>`**: runs `<command>` once or `n` times, reports total and
  average (if `n > 1`). Used to produce the benchmarks above.
- **`tint`**: shows the current theme's color distribution. Pass a mask
  (`0x...`, plain int, string) to preview it without editing your config.
  Any string instead and it gets run through an FNV-1a hash into a number.
  Pass `--loop` to cycle random masks forever until `^C`.
  Pass `--set ...` to apply a mask for the current session only.
- **`mls`**: a colorized `ls`, using `tint` on each file's full path so
  colors are stable across sessions (same path, same color, always).

Every prompt color comes from the same primitive: hash a string, get a
color. The `tint` mask controls how that hash gets distributed into hue/sat/
lum. `${PWD}` gets hashed for directory-based theming, file paths get hashed
for `mls`, all through the same code.

## License

Do whatever you want with this; no liability, no warranty, purely for fun.
If you use it, a mention linking back to the source repo is appreciated for more
people to get to run RATs on their daily SHELL intentionally, but not required.

Have fun~!
