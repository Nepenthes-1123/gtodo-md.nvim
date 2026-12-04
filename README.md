# gtodo-md.nvim

[![CI](https://github.com/Nepenthes-1123/gtodo-md.nvim/actions/workflows/ci.yml/badge.svg)](https://github.com/Nepenthes-1123/gtodo-md.nvim/actions/workflows/ci.yml)

[🇯🇵 日本語のドキュメントはこちら (Japanese)](README_ja.md)

A lightweight GTD (Getting Things Done) oriented Todo management plugin for Neovim, using pure Markdown.

A companion command-line tool and terminal UI, [`gtodo`](https://github.com/Nepenthes-1123/gtodo-md), works on the same files and can be used while Neovim is open (see [Command-line tool](#command-line-tool-gtodo)).

## Features
- **Data Isolation**: Easily separate private and work tasks by changing the `data_dir` configuration.
- **GTD Oriented**: Structured with `inbox.md`, `todo.md` (Today / Next / Waiting / Someday), `done.md`, `cancelled.md`, and project files.
- **Pure Neovim Experience**: Fast task viewing via floating windows, interactive task addition/editing, and automatic due-date sorting.
- **Automated Workflow**: Moving completed tasks, promoting overdue tasks to "Today", and automatic sorting run seamlessly in the background when you open `todo.md` or `inbox.md`.
- **Rich UI Integrations**:
  - **Syntax Highlighting & Virtual Text**: Beautifully colorizes tags, contexts, priorities (`(A)`, `(B)`), and displays human-readable relative dates (e.g., "Tomorrow") via virtual text.
  - **Statusline API**: Built-in API to easily show today's remaining tasks and inbox count on your statusline (Lualine, Heirline, etc.).
  - **Dashboard Widgets**: Ready-to-use widgets to show today's tasks directly on your Neovim startup screen (Snacks Dashboard, Alpha).
  - **Advanced Picker Integrations**: Supercharged task search via `snacks.picker`, `telescope`, or `fzf-lua`. Features multi-select (`<Tab>`) and instant task toggle (`x` or `<C-x>`) directly from the search window!

## Directory Structure
The following structure is automatically generated under your specified `data_dir` (default: `~/.local/share/gtodo-md`, see [Shared settings](#shared-settings-configjson--gtodojson)):
```
~/.local/share/gtodo-md/
├── inbox.md
├── todo.md
├── done.md
├── cancelled.md
└── projects/
    └── *.md
```

## Requirements

- Neovim **v0.12.0 or later**

Optional integrations: `snacks.nvim` (input / picker UI), `telescope.nvim` or
`fzf-lua` (search backend), `plenary.nvim` (only needed to run the test suite).

## Installation & Configuration

### 1. vim.pack (built into Neovim v0.12+)
Add the following to your `vim.pack.add` block:
```lua
vim.pack.add({
  "https://github.com/Nepenthes-1123/gtodo-md.nvim",
})
```
Then, call setup in your configuration file:
```lua
require("gtodo-md").setup({
  -- Options (defaults are shown below)
  data_dir = nil, -- Where your tasks live. When omitted: GTODO_DATA_DIR, config.json, then ~/.local/share/gtodo-md (see "Shared settings")
  use_default_keymaps = true,
  picker = "auto", -- "auto" | "snacks" | "telescope" | "fzf-lua" | "builtin"
  keymap_prefix = "<Leader>t", -- Prefix for default keymaps
  due_notification_cooldown = 1800, -- Minimum interval for overdue notifications (seconds)
  due_notification_persist = true, -- Persist notification cooldown across Neovim restarts
  waiting_warning_days = 2, -- Days before warning about Waiting tasks
  enable_waiting_warning = true, -- Enable Waiting tasks warnings
  waiting_warning_interval = 3600, -- Interval to check Waiting tasks warnings (seconds)
  enable_project_progress = true, -- Display progress bars just below the frontmatter of project files
  auto_move_inbox_to_today = true, -- Automatically move tasks with due dates of today/overdue from Inbox to Today on creation or edit
  float_ratio = { width = 0.8, height = 0.8 }, -- Width/height ratio (relative to the screen) shared by the todo/inbox/done/cancelled floats and the Queue view
  kanban_ratio = { width = 0.9, height = 0.8 }, -- Width/height ratio for the Kanban view (kept separate from float_ratio so shrinking the single floats doesn't also shrink the number of Kanban columns)
  border = "auto", -- Border style for every floating window this plugin opens. Takes the same values as nvim_open_win()'s border (see :h 'winborder' for the list). "auto" uses your global 'winborder' when it is set, and falls back to "rounded" otherwise. The Kanban layout accounts for whichever border ends up in effect.
  sections = { -- Customize todo.md section names (partial overrides are fine)
    TODAY = "Today",
    NEXT = "Next",
    WAITING = "Waiting",
    SOMEDAY = "Someday",
  },
})
```

> [!NOTE]
> Even if you save files like `todo.md` as another file (`:w backup.md`), the plugin's keybindings, due-date checks, and automated tasks will always target the original files located in `data_dir`.

> [!NOTE]
> If you customize `sections` after already using the plugin, existing `## Today`/`## Next`/`## Waiting`/`## Someday` headings in your `todo.md` keep working — no manual renaming needed. They're automatically recognized and rewritten to your custom names the next time the file is saved.

> [!NOTE]
> Each section needs its own name. A name that another section already uses, or that is another section's default name (e.g. `TODAY = "Next"`, even if you also rename `NEXT`), is rejected: that section falls back to its default name and an error is shown. Two sections sharing one heading would be read as a single section and written back merged.

### 2. lazy.nvim
```lua
{
  "Nepenthes-1123/gtodo-md.nvim",
  dependencies = { "nvim-lua/plenary.nvim" },
  config = function()
    require("gtodo-md").setup({
      use_default_keymaps = true,
      picker = "auto",
    })
  end
}
```

## UI Integrations

### Statusline (e.g., Lualine)
You can easily display the number of remaining tasks on your statusline:
```lua
-- Lualine
lualine_c = {
  function()
    local ok, lualine = pcall(require, "gtodo-md.integrations.lualine")
    if ok then return lualine.component()[1]() end
    return ""
  end,
}

-- Native statusline
vim.opt.statusline:append(" %{%v:lua.require('gtodo-md.api').get_statusline_string()%}")
```

### Dashboard (e.g., snacks.dashboard)
Display your tasks right when you open Neovim:
```lua
dashboard = {
  sections = {
    -- ... other sections
    function()
      local ok, gtodo = pcall(require, "gtodo-md.integrations.dashboard")
      if ok then return gtodo.snacks_section() end
      return { text = { { "gtodo-md not loaded", hl = "ErrorMsg" } } }
    end,
  }
}
```

### Pickers (Telescope / Snacks / fzf-lua)
When `picker = "auto"` is set, running `:GtodoSearch` (or `<Leader>t/`) automatically uses your installed picker. 
**Pro-tip**: You can select multiple tasks with `<Tab>`, and press `x` (Normal mode) or `<C-x>` (Insert mode) to mark them all as done directly from the picker!

## Keymaps
If `use_default_keymaps = true`, the prefix is `<Leader>t`.

### Global keymaps (available in all buffers)

| Keymap | Mode | Action |
| --- | --- | --- |
| `<Leader>tt` | Normal | Open `todo.md` in a floating window |
| `<Leader>ti` | Normal | Open `inbox.md` in a floating window |
| `<Leader>thd` | Normal | Open `done.md` in a floating window |
| `<Leader>thc` | Normal | Open `cancelled.md` in a floating window |
| `<Leader>ta` | Normal | Add/Edit task interactively (via UI prompts) |
| `<Leader>t/` | Normal | Search tasks (Tags, Contexts) using your picker |
| `<Leader>tq` | Normal | Open the Queue view (due dates grouped) |
| `<Leader>tk` | Normal | Open the Kanban view (see [Kanban view](#kanban-view)) |
| `<Leader>tT` | Normal | Edit or create a template (see [Templates and recurring tasks](#templates-and-recurring-tasks)) |
| `<Leader>tA` | Normal | Insert the tasks of a template into `inbox.md` |

### Buffer-local keymaps (available inside `todo.md` / `inbox.md`)

| Keymap | Mode | Action |
| --- | --- | --- |
| `<Leader>td` | Normal | Move task under cursor to `Today` section |
| `<Leader>tn` | Normal | Move task under cursor to `Next` section |
| `<Leader>tw` | Normal | Move task under cursor to `Waiting` section and set who it is waiting for (`wait:`) interactively. Empty input removes it. If the task is already in `Waiting`, only `wait:` is updated |
| `<Leader>ts` | Normal | Move task under cursor to `Someday` section |
| `<Leader>tx` | Normal | Toggle task completion (`[ ]` ↔ `[x]`) |
| `<Leader>tc` | Normal | Cancel task and move it to `cancelled.md` |
| `<Leader>tp` | Normal | Split task into subtasks or promote to a project |
| `<Leader>tjp` | Normal | Jump to the project file for the `+Project` tag under cursor |
| `<Leader>to` | Normal | Manually run due-date check & sort |

> [!NOTE]
> `wait:` belongs to tasks in the `Waiting` section. Moving a task to `Today` / `Next` / `Someday` removes its `wait:` tag.
> Tasks in `Waiting` are never auto-promoted to `Today` when their due date arrives (auto-promotion applies to `Inbox` / `Next` / `Someday`).

> [!TIP]
> The prompts for `wait:` (`<Leader>tw`), the project of a split (`<Leader>tp`), the `{{project}}` / `{{context}}` of a
> template and the search filter (used when no picker is installed) complete the values already in use with `<Tab>`.
> This works both with the built-in prompt and with the snacks.nvim input.

## Commands
- `:GtodoTodo` - Open `todo.md`
- `:GtodoInbox` - Open `inbox.md`
- `:GtodoDone` - Open `done.md`
- `:GtodoCancelled` - Open `cancelled.md`
- `:GtodoSort` - Manually sort tasks by due date and priority
- `:GtodoQueue` - Open Queue view
- `:GtodoKanban` - Open the Kanban view
- `:GtodoEditTemplate` / `:GtodoInsertTemplate` - Edit or create a template / insert its tasks into `inbox.md`
- `:GtodoArchiveTemplate` / `:GtodoRestoreTemplate` - Archive a template (moves it to `templates/archive/`) / restore it
- `:GtodoArchiveProject` / `:GtodoRestoreProject` - Archive a project / restore it. This sets `status:` in the project file's front
  matter to `archived` / `active`; the file is not moved. Archived projects are left out of the project lists

## Kanban view

`:GtodoKanban` (`<Leader>tk`) shows the `Someday`, `Next`, `Today` and `Waiting` sections of `todo.md` and `done.md` as five
columns side by side. Its size follows `kanban_ratio`.

| Key | Action |
| --- | --- |
| `h` / `l` | Focus the previous / next column |
| `j` / `k` | Move to the next / previous card |
| `d` / `n` / `w` / `s` | Move the card to `Today` / `Next` / `Waiting` (asks for `wait:`) / `Someday` |
| `x` | Toggle the card's completion |
| `q` / `<Esc>` | Close the Kanban view |

Cards are moved and completed through the same operations as the buffer-local keymaps, so the files are updated the
same way.

## Templates and recurring tasks

A template is a file `<data_dir>/templates/<name>.md` holding task lines that you add to `inbox.md` in one go.
Create or edit one with `:GtodoEditTemplate` (`<Leader>tT`) and insert it with `:GtodoInsertTemplate` (`<Leader>tA`).

- Relative due dates such as `due:+3d` or `due:mon` count from a base date you choose when inserting.
- `{{project}}` / `{{context}}` become a `+project` / `@context` tag, and any other `{{name}}` is replaced as is. You are
  asked for each value when inserting (leave it blank to omit it).

### Recurring tasks

Put a front matter at the very top of a template to have its tasks added automatically on given days:

```markdown
---
type: recurring
repeat: mon, thu
values:
  project: site
---
- [ ] Write the weekly report {{project}} due:+1d
```

`repeat:` is a comma-separated list. The tasks are added on every day that matches one of the items:

| Item | Days |
| --- | --- |
| `mon` … `sun` | That weekday |
| `1` … `31` | That day of the month (in a month without that day, its last day) |
| `end` | The last day of the month |
| `1st tue` … `4th tue`, `last fri` | That weekday in the given week of the month |
| `04-01` | That date every year (`02-29` is Feb 28 in other years) |

- The tasks are added to `inbox.md` by the daily rollover (the first time gtodo-md runs on a new day), and a task due
  today is moved to `Today` right away. Relative due dates count from the day the tasks were due to be added, so adding
  them late does not shift them.
- If neither Neovim nor `gtodo` ran for a while, only the latest missed occurrence is added.
- A new or restored template does not catch up on days before the rollover first sees it.
- `values:` fills the `{{name}}` placeholders when the tasks are added automatically, and is the default answer when you
  insert the template by hand. A recurring template with a placeholder that has no value is skipped with a warning.
- Archiving the template stops it. The day each template was last checked is kept in `.state.json`.

> [!NOTE]
> [`gtodo`](#command-line-tool-gtodo) supports recurring tasks from v0.1.1; earlier versions ignore the front matter. If such a version runs
> the daily rollover first on some day, the tasks are added by the next rollover Neovim runs, with the same due dates.

## Command-line tool (`gtodo`)

[gtodo](https://github.com/Nepenthes-1123/gtodo-md) is a command-line tool and terminal UI for the same files, for
when you are not in Neovim (scripts, another terminal, a machine without your Neovim setup). It finds the same
`data_dir` by the same rules (see [Shared settings](#shared-settings-configjson--gtodojson)) and gives the same results
for sorting, due-date promotion and the daily rollover. See its README for installation (GitHub Releases or mise).

You can use it while Neovim is open. Both take the same lock for automatic processing, and `gtodo` does not write a file
that changed after it read it. When `gtodo` changes a file you have open in Neovim, the buffer is reloaded and unsaved
edits in it are discarded, as with another Neovim instance (see
[Using multiple Neovim instances](#using-multiple-neovim-instances)).

## Shared settings (`config.json` / `gtodo.json`)

gtodo-md reads two optional JSON files. They hold the settings that every tool working on the
same data has to agree on, and are also read by [`gtodo`](#command-line-tool-gtodo).
**If you don't create them, nothing changes** — the plugin
never creates them for you, and `setup()` keeps working as before.

Both files are read once, when `setup()` runs. Restart Neovim after editing them.

### Where the data lives: `config.json`

`~/.config/gtodo-md/config.json` (`%APPDATA%\gtodo-md\config.json` on Windows). When
`XDG_CONFIG_HOME` is set, `$XDG_CONFIG_HOME/gtodo-md/config.json` is used on every OS. Set the
`GTODO_CONFIG` environment variable to use a different file.

```json
{ "data_dir": "~/Documents/gtodo-md" }
```

`data_dir` must be an absolute path or start with `~`. The directory is chosen in this order:

1. `data_dir` passed to `setup()`
2. the `GTODO_DATA_DIR` environment variable
3. `data_dir` in `config.json`
4. the default, `$XDG_DATA_HOME/gtodo-md` (`~/.local/share/gtodo-md`; `%LOCALAPPDATA%\gtodo-md` on Windows).
   If it does not exist but the old default `stdpath("data") .. "/gtodo-md"` (usually
   `~/.local/share/nvim/gtodo-md`) does, the old one is used, so existing data keeps working without
   being moved. With `NVIM_APPNAME`, the old default of that profile is tried first, then the one of the
   default `nvim` profile. If both the new and an old default exist, the new one is used and a warning is
   shown (a new default that is a symlink to the old one counts as the same directory).

`setup()` wins so that a per-project `data_dir` is not overridden by your global file. If it
names a different directory than 2 or 3, a warning is shown at startup, because `gtodo` does not
see `setup()` and will use the other directory. Remove `data_dir` from `setup()` to let the
shared setting decide.

### Settings that belong to the data: `<data_dir>/gtodo.json`

```json
{
  "sections": { "today": "Today", "next": "Next", "waiting": "Waiting", "someday": "Someday" },
  "auto_move_inbox_to_today": true
}
```

- `sections`: the same as `sections` in `setup()`, with lowercase keys. When it is present it
  decides all four names: a section you leave out gets its default name, not the name from
  `setup()`.
- `auto_move_inbox_to_today`: the same as the `setup()` option.

**What is written in `gtodo.json` takes precedence over `setup()`.** These settings describe the
files in that directory; if two tools used different section names, each would rewrite the
headings every time it saved. A warning is shown when `setup()` asks for something else.
Anything `gtodo.json` does not mention still comes from `setup()`.

Unknown keys are reported and ignored. A file that cannot be used (invalid JSON, a value of the
wrong type, an empty or duplicated section name) is reported as an error and ignored as a whole.
`:checkhealth gtodo-md` shows where `data_dir` came from and which settings `gtodo.json` decided.

## Using multiple Neovim instances

The same `data_dir` can be shared by several Neovim instances at once. To keep them in
sync, gtodo-md treats **the file on disk as the source of truth** for the files it manages
(`inbox.md`, `todo.md`, `done.md`, `cancelled.md`, `projects/*.md`). This has two
consequences you should be aware of:

- **Unsaved edits are discarded when the file changes on disk.** If another instance (or
  `gtodo`, or an external tool such as a sync client or `git pull`) writes the file while you have unsaved
  changes in it, the buffer is reloaded from disk without the usual
  `[O]K, (L)oad File:` prompt. Press `u` to bring your edits back.
- **Persistent undo (`'undofile'`) is disabled for these buffers.** Undo files are not
  locked between processes, so multiple instances reloading the same file would fight over
  the same undo file and raise `E828: Cannot open undo file for writing`. In-buffer undo is
  unaffected.

Neither applies to files outside `data_dir` — your own settings are left alone.

The autosave that runs when you leave a floating window is an ordinary `:write`. If another
instance saves the same file while you are editing it in a float, Vim shows its usual
`WARNING: The file has been changed since reading it!!!` prompt. Answering `y` overwrites
the other instance's changes, exactly as a plain `:w` would. Answering `n` leaves the file
untouched and keeps the float open; the buffer is then reloaded from disk as described
above, and you can press `u` in the float to get your edits back. Note that saving the
restored edits overwrites the other instance's changes.

## License
MIT License
