# gtodo-md.nvim

GTD（Getting Things Done）の軽量版を Neovim 内で Markdown を使用して実現するための Todo 管理プラグインです。

同じファイルを扱うコマンドラインツール・端末 UI の [`gtodo`](https://github.com/Nepenthes-1123/gtodo-md) もあり、Neovim を開いたまま使えます（「[コマンドラインツール (`gtodo`)](#コマンドラインツール-gtodo)」を参照）。

## 特徴
- **PCごとのデータ分離**: 設定で `data_dir` を切り替えるだけで、プライベート用/仕事用のタスクデータを完全分離できます。
- **GTD指向 of GToDo**: Inbox, Todo (Today / Next / Waiting / Someday), Done, Cancelled のファイル及びプロジェクトファイルで構成されます。
- **Neovim内完結**: フローティングウィンドウでの素早いタスク閲覧、対話型でのタスク追加・編集、自動期日順ソートが利用可能です。
- **自動処理**: `todo.md` や `inbox.md` を開いた際に、完了タスクの移動、期日切れタスクの自動昇格、自動ソートがバックグラウンドで実行されます。
- **タイマー機能**: Neovim 起動中の日付変更検知によるタスク移動や、Waiting タスクの期日通知（1時間おき）が動作します。
- **AND絞り込み検索**: クイックフィックスリストを利用した、タグ・コンテキスト・完了状態でのAND検索が可能です。

## ディレクトリ構成
指定した `data_dir`（未指定時のデフォルト: `~/.local/share/gtodo-md`。[共有設定](#共有設定-configjson--gtodojson)を参照）配下に以下の構造が自動生成されます。
```
~/.local/share/gtodo-md/
├── inbox.md
├── todo.md
├── done.md
├── cancelled.md
└── projects/
    └── *.md
```

## 必要要件

- Neovim **v0.12.0 以降**

任意の連携先: `snacks.nvim`(入力・ピッカーUI)、`telescope.nvim` または `fzf-lua`
(検索バックエンド)、`plenary.nvim`(テストスイートの実行にのみ必要)。

## インストールと設定

### 1. vim.pack (Neovim v0.12+ 組み込み) の場合
`plugins/init.lua` 等の `vim.pack.add` の中に以下を追記します。
```lua
vim.pack.add({
  "https://github.com/Nepenthes-1123/gtodo-md.nvim",
})
```
そして、設定ファイル（`init.lua` など）でセットアップを実行します。
```lua
require("gtodo-md").setup({
  -- オプション (省略した場合はデフォルト値が使用されます)
  data_dir = nil, -- タスクを置く場所。省略すると GTODO_DATA_DIR、config.json、~/.local/share/gtodo-md の順に決まります(「共有設定」を参照)
  use_default_keymaps = true,
  picker = "auto", -- "auto" | "snacks" | "telescope" | "fzf-lua" | "builtin"
  keymap_prefix = "<Leader>t", -- キーマップの接頭辞 (他のプラグインと競合する場合は変更してください)
  due_notification_cooldown = 1800, -- 期限切れ通知の最小間隔 (秒)。デフォルト 30 分
  due_notification_persist = true, -- Neovim 終了後も通知制限時間を維持するかどうか (false で起動中のみ)
  waiting_warning_days = 2, -- Waiting タスクの期限警告日数 (デフォルト 2 日)
  enable_waiting_warning = true, -- Waiting タスクの期限警告通知を有効にするかどうか (デフォルト true)
  waiting_warning_interval = 3600, -- Waiting タスク警告のチェック間隔 (秒) (デフォルト 3600 秒 = 1時間)
  enable_project_progress = true, -- プロジェクトファイルのフロントマター直下に進捗バーを表示するかどうか (デフォルト true)
  auto_move_inbox_to_today = true, -- Inbox内でタスクを追加・編集した際、期日が「今日・過去」であれば自動的にTodayへ移動するかどうか
  float_ratio = { width = 0.8, height = 0.8 }, -- todo/inbox/done/cancelledのフロートとQueueビューが共有する横幅/高さの比率(画面に対する割合)
  kanban_ratio = { width = 0.9, height = 0.8 }, -- カンバンビュー専用の横幅/高さの比率(float_ratioとは別キー。単一フロートを小さくしてもカンバンの列数が減らないようにするため)
  border = "auto", -- このプラグインが開く全フローティングウィンドウの罫線スタイル。nvim_open_win の border と同じ値を取る(値の一覧は :h 'winborder' 参照)。"auto" は 'winborder' を設定していればそれに委ね、無ければ "rounded" を使う(カンバンのレイアウト計算も実際に効く罫線に追従する)
  sections = { -- todo.md のセクション名をカスタマイズ(一部のキーだけの上書きも可)
    TODAY = "Today",
    NEXT = "Next",
    WAITING = "Waiting",
    SOMEDAY = "Someday",
  },
})
```

> [!NOTE]
> `todo.md` などのファイルを `:w backup.md` 等で別名保存した場合でも、プラグイン側の各種キーバインド、期限チェック、自動移動処理は常に `data_dir` に設定された元のタスクファイルを対象にして動作し続けます。

> [!NOTE]
> 既にプラグインを使い始めた後で `sections` をカスタマイズしても、`todo.md` 内の既存の `## Today`/`## Next`/`## Waiting`/`## Someday` 見出しはそのまま動作し続けます(手動でのリネームは不要です)。次回保存時に自動的に認識され、カスタム名へ書き換えられます。

> [!NOTE]
> セクション名はセクションごとに別の名前にしてください。他のセクションが使っている名前や、他のセクションのデフォルト名(例: `TODAY = "Next"`。`NEXT` を別の名前へ変えていても同じです)は受け付けず、そのセクションをデフォルト名へ戻してエラーを表示します。2つのセクションが同じ見出しを指すと、1つのセクションとして読まれ、合流したまま書き戻されるためです。


### 2. lazy.nvim の場合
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

### 3. pckr.nvim の場合
```lua
require('pckr').add({
  { 'Nepenthes-1123/gtodo-md.nvim',
    requires = { 'nvim-lua/plenary.nvim' },
    config = function()
      require('gtodo-md').setup({
        use_default_keymaps = true,
        picker = "auto",
      })
    end
  };
})
```

### 4. mini.deps の場合
```lua
local MiniDeps = require('mini.deps')
MiniDeps.add({
  source = 'Nepenthes-1123/gtodo-md.nvim',
  depends = { 'nvim-lua/plenary.nvim' }
})
require('gtodo-md').setup({
  use_default_keymaps = true,
  picker = "auto",
})
```

## キーバインド

デフォルトでは `<Leader>t` がキーマップの接頭辞（プレフィックス）として使用されます。

### キーバインドのカスタマイズと競合対策
`<Leader>t` が他のプラグイン（ターミナル呼び出しや Telescope など）と競合する場合は、`setup` オプションの `keymap_prefix` を使用して**接頭辞を一括で変更**できます。

また、`keymap_prefix` は 3打キー（例: `<Leader>to`）に設定して、キーの階層を深くすることも可能です。

#### 設定例（接頭辞を `<Leader>o` (Organizerの頭文字) に一括変更する場合）:
```lua
require("gtodo-md").setup({
  keymap_prefix = "<Leader>o", 
})
```
これにより、Todoを開くキーは `<Leader>ot`、タスク追加は `<Leader>oa` のように一括で安全に変更されます。

#### 設定例（キーバインドを完全に無効化して個別に割り当てる場合）:
```lua
require("gtodo-md").setup({
  use_default_keymaps = false, -- デフォルトキーマップを登録しない
})

-- 個別に好きなキーで割り当てる
vim.keymap.set('n', '<Leader>tt', function() require('gtodo-md.ui').open_todo_float() end, { desc = "Toggle Todo float" })
vim.keymap.set('n', '<Leader>ta', function() require('gtodo-md').add_or_edit_task() end, { desc = "Add or edit task" })
```

### グローバルキーマップ (すべてのバッファで有効、以下はデフォルト `<Leader>t` の例)
| キー | 動作 |
|---|---|
| `<Leader>tt` | `todo.md` をフローティング表示で開く |
| `<Leader>ti` | `inbox.md` をフローティング表示で開く |
| `<Leader>thd` | `done.md` (完了履歴) をフローティング表示で開く |
| `<Leader>thc` | `cancelled.md` (キャンセル履歴) をフローティング表示で開く |
| `<Leader>ta` | 空行や他のバッファでは新規タスク追加。タスク行にいる場合はタスクの編集。 |
| `<Leader>tq` | Queue ビューを開く（期限付きタスクを日付順に一覧表示） |
| `<Leader>tk` | カンバンを開く（「[カンバン](#カンバン)」を参照） |
| `<Leader>tT` | テンプレートを作成・編集する（「[テンプレートと定期タスク](#テンプレートと定期タスク)」を参照） |
| `<Leader>tA` | テンプレートのタスクを `inbox.md` へ挿入する |
| `<Leader>t/` | タグ（`+`）、コンテキスト（`@`）、完了状態（`[ ]` / `[x]`）でのAND検索 |

### バッファローカルキーマップ (`todo.md` / `inbox.md` でのみ有効、以下はデフォルト `<Leader>t` の例)
| キー | 動作 |
|---|---|
| `<Leader>td` | カーソル行を `Today` セクションへ移動 |
| `<Leader>tn` | カーソル行を `Next` セクションへ移動 |
| `<Leader>tw` | カーソル行を `Waiting` セクションへ移動し、待ち先（`wait:`）を対話的に設定（空入力で削除）。既に `Waiting` にいる場合はセクションを移動せず `wait:` のみ更新 |
| `<Leader>ts` | カーソル行を `Someday` セクションへ移動 |
| `<Leader>tx` | `[ ]` / `[x]` をトグル（完了時に `completed_at:YYYY-MM-DD` を付与） |
| `<Leader>tc` | カーソル行のタスクをキャンセルし、`cancelled.md` へ移動 |
| `<Leader>tp` | タスクを分割してサブタスク化（Split）、またはプロジェクトへ昇格（Promote） |
| `<Leader>tjp` | カーソル上の `+プロジェクト名` から対応するプロジェクトファイルへジャンプ（存在しない場合はテンプレートから自動作成） |
| `<Leader>to` | 手動での期日チェック & 自動ソート実行 |

> [!NOTE]
> `wait:` は `Waiting` セクションに属するタスクの情報として扱われます。`Today` / `Next` / `Someday` へ移動すると `wait:` は削除されます。
> また `Waiting` のタスクは、期日が来ても `Today` へ自動昇格しません（自動昇格の対象は `Inbox` / `Next` / `Someday` です）。

> [!TIP]
> 待ち先（`<Leader>tw`）・分割のプロジェクト（`<Leader>tp`）・テンプレートの `{{project}}` / `{{context}}`・検索（ピッカーが無いとき）の入力では、`<Tab>` で使われている値を補完できます。組み込みの入力欄でも snacks.nvim の入力欄でも使えます。

## コマンド
- `:GtodoTodo` : `todo.md` をフローティング表示で開きます。
- `:GtodoInbox` : `inbox.md` をフローティング表示で開きます。
- `:GtodoDone` : `done.md` をフローティング表示で開きます。
- `:GtodoCancelled` : `cancelled.md` をフローティング表示で開きます。
- `:GtodoSort` : `todo.md` を手動で期日順にソートします。
- `:GtodoSearch` : タグやコンテキストでタスクをAND絞り込み検索します。
- `:GtodoQueue` : Queue ビューを開きます。期限付き未完了タスクを「期限切れ / 今日〜7日後 / それ以降」のグループで一覧表示します。
- `:GtodoKanban` : カンバンを開きます。
- `:GtodoEditTemplate` / `:GtodoInsertTemplate` : テンプレートを作成・編集します / テンプレートのタスクを `inbox.md` へ挿入します。
- `:GtodoArchiveTemplate` / `:GtodoRestoreTemplate` : テンプレートをアーカイブします（`templates/archive/` へ移します） / 元に戻します。
- `:GtodoArchiveProject` / `:GtodoRestoreProject` : プロジェクトをアーカイブします / 元に戻します。プロジェクトファイルのフロントマターの `status:` を `archived` / `active` に書き換えるだけで、ファイルは動かしません。アーカイブしたプロジェクトは、プロジェクトの一覧に出なくなります。

## カンバン

`:GtodoKanban`（`<Leader>tk`）は、`todo.md` の `Someday`・`Next`・`Today`・`Waiting` と `done.md` を 5 つの列に並べて表示します。大きさは `kanban_ratio` で決まります。

| キー | 動作 |
| --- | --- |
| `h` / `l` | 前 / 次の列へ |
| `j` / `k` | 次 / 前のカードへ |
| `d` / `n` / `w` / `s` | カードを `Today` / `Next` / `Waiting`（待ち先を尋ねます） / `Someday` へ移す |
| `x` | カードの完了を切り替える |
| `q` / `<Esc>` | カンバンを閉じる |

カードの移動と完了は、バッファローカルキーマップと同じ操作で行うので、ファイルも同じように書き換わります。

## テンプレートと定期タスク

テンプレートは、まとめて `inbox.md` へ足すタスク行を書いておくファイル `<data_dir>/templates/<名前>.md` です。`:GtodoEditTemplate`（`<Leader>tT`）で作成・編集し、`:GtodoInsertTemplate`（`<Leader>tA`）で挿入します。

- `due:+3d` や `due:mon` のような相対の期日は、挿入するときに選ぶ基準日から数えます。
- `{{project}}` / `{{context}}` は `+project` / `@context` のタグになり、それ以外の `{{名前}}` は値をそのまま埋めます。挿入するときに値を尋ねます（空にするとタグごと省きます）。

### 定期タスク

テンプレートの先頭にフロントマターを書くと、決まった日にタスクを自動で足します。

```markdown
---
type: recurring
repeat: mon, thu
values:
  project: site
---
- [ ] 週報を書く {{project}} due:+1d
```

`repeat:` には次の項目を `,` で区切って並べます。どれか 1 つに当たる日に足します。

| 項目 | 足す日 |
| --- | --- |
| `mon` 〜 `sun` | その曜日 |
| `1` 〜 `31` | 毎月その日（その日が無い月は月末） |
| `end` | 毎月の月末 |
| `1st tue` 〜 `4th tue`、`last fri` | 毎月の第 1〜第 4・最終のその曜日 |
| `04-01` | 毎年その日（`02-29` は閏年でない年は 2/28） |

- 日付が変わって最初の整理（その日に gtodo-md が最初に動いたとき）で `inbox.md` へ足し、期日が今日のタスクはその場で `Today` へ移します。相対の期日は足すはずだった日から数えるので、足すのが遅れても期日はずれません。
- Neovim も `gtodo` もしばらく開かなかった後は、逃した回のうち最後の 1 回分だけを足します。
- 作ったばかり・元に戻したばかりのテンプレートは、整理が初めて見た日より前の回をさかのぼって足しません。
- `values:` の値は、自動で足すときに `{{名前}}` へ入れ、手で挿入するときは尋ねるときの初期値になります。値の無い `{{名前}}` がある定期タスクは、警告して足しません。
- テンプレートをアーカイブすると足さなくなります。テンプレートごとに、どの日まで確かめたかを `.state.json` に記録します。

> [!NOTE]
> [`gtodo`](#コマンドラインツール-gtodo) は v0.1.1 から定期タスクに対応しています。それより前の版はフロントマターを無視します。そうした版がある日の整理を先に済ませた場合、その日の分は Neovim が次に整理するときに、同じ期日で足します。

## コマンドラインツール (`gtodo`)

[gtodo](https://github.com/Nepenthes-1123/gtodo-md) は、同じファイルを扱うコマンドラインツールと端末 UI です。Neovim の外（スクリプト、別の端末、Neovim の設定が無いマシン）からタスクを扱えます。データの場所は同じ規則で決まり（「共有設定」を参照）、並べ替え・期日による昇格・日次の整理の結果も同じです。入れ方は gtodo の README を見てください（GitHub Releases か mise）。

Neovim を開いたまま使えます。自動処理には同じロックを使い、`gtodo` は読んだ後に変わったファイルを書きません。`gtodo` が Neovim で開いているファイルを書き換えると、他の Neovim インスタンスが書いたときと同じく、そのバッファを再読み込みして未保存の編集を破棄します（「[複数の Neovim を同時に使う場合](#複数の-neovim-を同時に使う場合)」を参照）。

## 共有設定 (`config.json` / `gtodo.json`)

gtodo-md は、任意で置ける 2 つの JSON ファイルを読みます。同じデータを扱うツールどうしで揃えておく必要がある設定を書くファイルで、[`gtodo`](#コマンドラインツール-gtodo) も読みます。**作らなければ、何も変わりません。** プラグインがこれらのファイルを作ることはなく、`setup()` は今までどおり使えます。

どちらのファイルも、読むのは `setup()` を実行するときの 1 回だけです。書き換えたら Neovim を再起動してください。

### データの場所: `config.json`

`~/.config/gtodo-md/config.json` (Windows は `%APPDATA%\gtodo-md\config.json`)。`XDG_CONFIG_HOME` を設定していれば、どの OS でも `$XDG_CONFIG_HOME/gtodo-md/config.json` を使います。環境変数 `GTODO_CONFIG` で別のファイルを指定できます。

```json
{ "data_dir": "~/Documents/gtodo-md" }
```

`data_dir` には絶対パスか `~` で始まるパスを書きます。データディレクトリは次の順で決まります。

1. `setup()` に渡した `data_dir`
2. 環境変数 `GTODO_DATA_DIR`
3. `config.json` の `data_dir`
4. 既定の `$XDG_DATA_HOME/gtodo-md` (`~/.local/share/gtodo-md`。Windows は `%LOCALAPPDATA%\gtodo-md`)。
   これが無く、以前の既定 `stdpath("data") .. "/gtodo-md"` (通常は `~/.local/share/nvim/gtodo-md`) があれば、そちらを使います。既存のデータは移さずにそのまま使えます。`NVIM_APPNAME` を設定していればそのプロファイルの以前の既定を先に、次に既定の名前 (`nvim`) のものを探します。新しい既定と以前の既定の両方がある場合は新しい既定を使い、警告を出します (新しい既定が以前の既定へのシンボリックリンクなら同じ場所として扱います)。

`setup()` を最優先にしているのは、プロジェクトごとに変えた `data_dir` が全体の設定ファイルに上書きされないようにするためです。`setup()` の指定が 2・3 と違う場所を指していると、起動時に警告を出します。`gtodo` は `setup()` を読まないので、別の場所を使うためです。共有設定に任せるなら、`setup()` から `data_dir` を消してください。

### データに付く設定: `<data_dir>/gtodo.json`

```json
{
  "sections": { "today": "Today", "next": "Next", "waiting": "Waiting", "someday": "Someday" },
  "auto_move_inbox_to_today": true
}
```

- `sections`: `setup()` の `sections` と同じです。キーは小文字で書きます。これがあると 4 つの名前はすべてここから決まり、書かなかったセクションは `setup()` の名前ではなく既定の名前になります。
- `auto_move_inbox_to_today`: `setup()` の同じ名前のオプションと同じです。

**`gtodo.json` に書いた項目は、`setup()` より優先されます。** これらはそのディレクトリのファイルの形を決める設定で、2 つのツールが別のセクション名を使うと、保存のたびに互いの見出しを書き換え続けるためです。`setup()` が別の値を指定していれば警告を出します。`gtodo.json` に書いていない項目は、今までどおり `setup()` の値を使います。

知らないキーは警告して無視します。使えないファイル (JSON として読めない・値の型が違う・セクション名が空または重複している) はエラーを出し、ファイル全体を無視します。`data_dir` をどこから決めたか、どの設定を `gtodo.json` が決めたかは `:checkhealth gtodo-md` で確かめられます。

## 複数の Neovim を同時に使う場合

同じ `data_dir` を複数の Neovim インスタンスで同時に開けます。インスタンス間の同期を保つため、gtodo-md は管理対象ファイル（`inbox.md` / `todo.md` / `done.md` / `cancelled.md` / `projects/*.md`）について **ディスク上のファイルを正** として扱います。これに伴い、次の2点が通常の Neovim と異なります。

- **ディスクが変わった時点で、未保存の編集は破棄されます。** あるファイルに未保存の変更を持った状態で、他インスタンス（あるいは `gtodo`、同期ソフトや `git pull` などの外部ツール）が同じファイルを書き換えると、`[O]K, (L)oad File:` の確認プロンプトを出さずにディスクの内容へ再読み込みします。破棄された編集は `u`（undo）で戻せます。
- **これらのバッファでは永続 undo（`'undofile'`）を無効にします。** undo ファイルはプロセス間でロックされないため、複数インスタンスが同じファイルをリロードすると同一の undo ファイルを奪い合い、`E828: Cannot open undo file for writing` が発生します。バッファ内の undo は従来どおり使えます。

いずれも `data_dir` 配下のファイルにのみ適用され、それ以外のファイルの設定には影響しません。

フロートを離れたときの自動保存は、通常の `:write` です。フロートで編集している間に他のインスタンスが同じファイルを保存すると、Vim の `WARNING: The file has been changed since reading it!!!` という確認が出ます。`y` と答えると、通常の `:w` と同じく他のインスタンスの変更を上書きします。`n` と答えるとファイルは書き換えず、フロートは開いたまま残ります。その後、前述のとおりディスクの内容へ再読み込みされますが、フロート内で `u` を押すと編集を戻せます。ただし、戻した編集を保存すると他のインスタンスの変更は上書きされます。

## ライセンス
MIT License
