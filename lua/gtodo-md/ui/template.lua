local M = {}
local config = require("gtodo-md.config")
local io_mod = require("gtodo-md.io")
local task_mod = require("gtodo-md.task")
local utils_mod = require("gtodo-md.utils")
local recurring_logic = require("gtodo-md.logic.recurring")

-- テンプレート関連のパス組み立てをここへ集約する。
local function templates_dir(data_dir)
	return data_dir .. "/templates"
end

local function template_path(data_dir, name)
	return string.format("%s/%s.md", templates_dir(data_dir), name)
end

-- アーカイブ関連のパス組み立て。projects/*.md と違いテンプレートはfrontmatterを
-- 持たないため、templates/<name>.md <-> templates/archive/<name>.md の「移動」
-- 自体がアーカイブ/復元操作になる。
local function archive_dir(data_dir)
	return templates_dir(data_dir) .. "/archive"
end

local function archived_template_path(data_dir, name)
	return string.format("%s/%s.md", archive_dir(data_dir), name)
end

-- 予約プレースホルダー名 → タグの接頭辞。resolve_placeholders がこのテーブルを
-- ルックアップして resolve_reserved_tag を呼び分ける(if/elseif の決め打ちを避けるため)。
local RESERVED_PLACEHOLDER_PREFIXES = { project = "+", context = "@" }

-- テンプレートから挿入するタスクへ引き継いではいけないタグ。id/completed_at/done/
-- cancelled は task.lua の M.NON_INHERITABLE_TAGS(ui/split.lua の子タスクと同じ基準)
-- による。共有テーブルを直接汚染しないよう、ここではコピーへ created を追加する。
-- created は split.lua の子タスクでは意図的に継承されるが(CLAUDE.md参照)、
-- テンプレートは時間を跨いで繰り返し使うものなので、実タスク行のコピペ等で
-- created が紛れ込んでいた場合に古い日付を引きずるのは望ましくない。挿入された
-- タスクは通常の新規タスク追加と同じく created 未設定の状態にする。
local TEMPLATE_NON_INHERITABLE_TAGS = {}
for k, v in pairs(task_mod.NON_INHERITABLE_TAGS) do
	TEMPLATE_NON_INHERITABLE_TAGS[k] = v
end
TEMPLATE_NON_INHERITABLE_TAGS.created = true

-- テンプレートファイルのパス(定期タスクを作る recurring.lua が使う)。
function M.path(name)
	return template_path(config.get("data_dir"), name)
end

-- 一覧に出す名前。定期タスクなら作る日を、定期タスクとして読めなければその理由を添える。
function M.label(name)
	local def = recurring_logic.read_definition(io_mod.read_lines(template_path(config.get("data_dir"), name)))
	if def.error then
		return string.format("%s  (recurring: %s)", name, def.error)
	end
	if def.recurring then
		return string.format("%s  (repeat: %s)", name, def.repeat_text)
	end
	return name
end

-- 既存テンプレート一覧の取得(最近更新された順)。ui/prompt.lua の get_projects と同じ方式。
function M.list_templates()
	local data_dir = config.get("data_dir")
	return io_mod.list_md_basenames_by_mtime(templates_dir(data_dir))
end

-- アーカイブ済みテンプレート一覧の取得。list_templates と同じ方式で、
-- templates/archive/ が無ければ list_md_basenames_by_mtime 自身が空配列を返す。
function M.list_archived_templates()
	local data_dir = config.get("data_dir")
	return io_mod.list_md_basenames_by_mtime(archive_dir(data_dir))
end

-- テンプレート名は後で data_dir/templates/<name>.md へそのまま埋め込まれるため、
-- パストラバーサルを防ぐ目的で英数字・ハイフン・アンダースコアのみ許可する。
function M.validate_name(name)
	if type(name) ~= "string" or name == "" then
		return false
	end
	return name:match("^[%w%-_]+$") ~= nil
end

-- テンプレートファイルが無ければ、記法メモ付きで新規作成する(冪等)。
function M.ensure_template_file(name)
	if not M.validate_name(name) then
		vim.notify(string.format("[gtodo-md] invalid template name: %s", tostring(name)), vim.log.levels.ERROR)
		return false
	end

	local data_dir = config.get("data_dir")

	-- アーカイブ済みの同名テンプレートが存在する場合、ここで気付かず新規作成すると
	-- 以後どちらの名前もarchive_template_file/restore_template_fileの衝突検出で
	-- 弾かれ続け、アーカイブ側の内容がUIから到達不能になる(#5)。
	if vim.fn.filereadable(archived_template_path(data_dir, name)) ~= 0 then
		vim.notify(
			string.format("[gtodo-md] template '%s' is archived; restore it or choose a different name", name),
			vim.log.levels.ERROR
		)
		return false
	end

	if not utils_mod.ensure_dir(templates_dir(data_dir)) then
		vim.notify(
			string.format("[gtodo-md] failed to create templates directory: %s", templates_dir(data_dir)),
			vim.log.levels.ERROR
		)
		return false
	end

	local file = template_path(data_dir, name)
	if vim.fn.filereadable(file) == 0 then
		local template = {
			"<!--",
			"記法メモ: - [ ] タスク内容 +project @context due:YYYY-MM-DD wait:理由",
			"due: は due:+3d / due:today / due:mon のような相対指定も可能(挿入時に選ぶ基準日から解決されます)",
			"+project/@context の代わりに {{project}}/{{context}} と書くと、挿入時に値を尋ねられます(複数プロジェクトで使い回すテンプレート向け)",
			"優先度は内容の先頭に (A) のように付与 (例: - [ ] (A) 重要なタスク)",
			"このコメント行は挿入時に自動で無視されます",
			"",
			"定期タスクにするには、ファイルの先頭 (このコメントより前) に次のように書きます:",
			"  ---",
			"  type: recurring",
			"  repeat: mon, thu",
			"  values:",
			"    project: site",
			"  ---",
			"repeat には mon〜sun (曜日)、1〜31 (日。その月に無い日は月末)、end (月末)、",
			"2nd tue / last fri (何週目かの曜日)、04-01 (毎年の月日) を , で区切って並べます",
			"当たる日の日次の整理で inbox.md へ足し、due:+3d はその日から数えます",
			"values: には {{名前}} に入れる値を書きます (手で挿入するときは初期値になります)",
			"-->",
			"",
		}
		local written, err = io_mod.atomic_write(file, table.concat(template, "\n") .. "\n")
		if not written then
			vim.notify(
				string.format("[gtodo-md] failed to create template file: %s (%s)", file, err),
				vim.log.levels.ERROR
			)
			return false
		end
	end

	return true
end

-- 行中の{{名前}}トークン(名前は[%w_]+、値の自由度とは別物の識別子)を出現順・重複無しで
-- 拾う純関数。タグ境界の判定は一切行わない(境界の判定は resolve_placeholders 側の責務)。
-- タスク行として解釈できない行(記法メモの<!-- -->や見出し等)は対象外とする —
-- ensure_template_file が生成する説明文自体に "{{project}}/{{context}}" という
-- 文字列が含まれるため、task_mod.parse で判定しないと説明文まで拾ってしまう。
function M.list_placeholder_names(lines)
	local names = {}
	local seen = {}
	for _, line in ipairs(lines) do
		if task_mod.parse(line) then
			for name in line:gmatch("{{([%w_]+)}}") do
				if not seen[name] then
					seen[name] = true
					table.insert(names, name)
				end
			end
		end
	end
	return names
end

-- {{project}}/{{context}}は予約トークンで、トークン自体がタグ全体(+value/@value)を表す。
-- 値が非空ならトークンをそのまま "+value"/"@value" へ置換する(周囲の空白には触れない)。
-- 値が空/未回答(valuesにキーが無い場合も同じ扱い)なら、タグごと消すと同時に周囲の
-- 空白も畳んで単一の半角スペースに揃える(二重空白/ゼロ空白を防ぐ)。
-- gsub の第3引数(置換文字列)にユーザー入力をそのまま渡すと、値に "%" が含まれた
-- 場合に Lua の置換文字列の仕様(%1-%9はキャプチャ参照、%%のみ単一の%、それ以外は
-- エラー)に巻き込まれる。関数を渡せば戻り値はパターン解釈されずそのまま挿入される。
local function resolve_reserved_tag(line, name, prefix, value)
	-- 値の頭にタグの記号が付いていても二重にしない (`+site` → `+site`。以前は `++site` になっていた)。
	if value and value:sub(1, 1) == prefix then
		value = value:sub(2)
	end
	if value and value ~= "" then
		return (line:gsub("{{" .. name .. "}}", function()
			return prefix .. value
		end))
	end
	return (line:gsub("%s*{{" .. name .. "}}%s*", " "))
end

-- 挿入するときに尋ねたプレースホルダーの値を整える。前後の空白を除き、{{project}}/{{context}} では
-- 頭の `+`/`@` も除く。{{project}}/{{context}} の値に空白があると、タグの後ろが本文へ混ざって別の
-- タスクになるため断る (nil とエラーの文言を返す)。
function M.normalize_placeholder_value(name, value)
	local trimmed = vim.trim(value or "")
	local prefix = RESERVED_PLACEHOLDER_PREFIXES[name]
	if not prefix then
		return trimmed
	end
	if trimmed:sub(1, 1) == prefix then
		trimmed = trimmed:sub(2)
	end
	if trimmed:find("%s") then
		return nil, string.format("{{%s}}: %q cannot be a %s tag (it has spaces)", name, trimmed, prefix .. name)
	end
	return trimmed
end

-- {{名前}}トークンを解決する純関数。project/context は上記の予約タグ置換、それ以外は
-- 単純な文字列置換(本文への自由埋め込み用、タグ境界の判定は行わない)。
function M.resolve_placeholders(lines, values)
	values = values or {}
	local result = {}
	for _, line in ipairs(lines) do
		local resolved = line
		local seen = {}
		for name in line:gmatch("{{([%w_]+)}}") do
			if not seen[name] then
				seen[name] = true
				local prefix = RESERVED_PLACEHOLDER_PREFIXES[name]
				if prefix then
					resolved = resolve_reserved_tag(resolved, name, prefix, values[name])
				else
					local value = values[name] or ""
					resolved = resolved:gsub("{{" .. name .. "}}", function()
						return value
					end)
				end
			end
		end
		table.insert(result, resolved)
	end
	return result
end

-- タスク行だけを抽出し、テンプレートから継承させないタグを外した上で再serializeする。
--
-- テンプレートは繰り返し使い回すものなので、due:の相対指定(due:+3d 等)を
-- 「挿入した瞬間の実日付」ではなく base_time(省略時は従来通り実際の今日) 基準で
-- 解決したい。しかし task_mod.parse は内部で utils.parse_due_date を base_time無しで
-- 呼ぶため、base_time を注入する余地が無い(task.lua の parse/serialize 契約は
-- テンプレート機能のためだけに変更できない)。そこでここで先に due: タグの位置を
-- task_mod.tag_ranges で特定し、生の相対指定を base_time 基準の絶対日付へ
-- 置換してから task_mod.parse へ渡す(以降は通常の絶対日付として素直にパースされる)。
--
-- placeholder_values が渡されれば、{{project}}等のプレースホルダーをdue:解決より前に
-- 解決する。tag_ranges は "{{...}}" を認識できない(TAG_PATTERNSの許容文字集合に
-- 中括弧が無い)ため、tag_ranges が動く時点で既に本物の +value/@value タグになって
-- いなければならない。
function M.extract_task_lines(lines, base_time, placeholder_values)
	local resolved_lines = placeholder_values and M.resolve_placeholders(lines, placeholder_values) or lines
	local result = {}
	for _, line in ipairs(resolved_lines) do
		local resolved_line = line
		for _, r in ipairs(task_mod.tag_ranges(line)) do
			if r.key == "due" then
				-- tag_ranges の範囲は直前の空白を含む(highlight.lua の due日付ハイライトと同じ剥がし方)。
				local raw = line:sub(r.start_col + 1, r.end_col)
				local lead = raw:match("^%s*")
				local raw_value = raw:sub(#lead + 1):match("^due:(.*)$")
				local resolved = raw_value and utils_mod.parse_due_date(raw_value, base_time)
				if resolved and resolved ~= raw_value then
					local tag_start = r.start_col + #lead
					resolved_line = line:sub(1, tag_start) .. "due:" .. resolved .. line:sub(r.end_col + 1)
				end
				break
			end
		end

		local task = task_mod.parse(resolved_line)
		if task then
			for key in pairs(TEMPLATE_NON_INHERITABLE_TAGS) do
				task[key] = nil
			end
			table.insert(result, task_mod.serialize(task))
		end
	end
	return result
end

-- テンプレートのタスク行を inbox.md 末尾へ追記する。
-- lines が渡された場合は、既に読み込み済みの内容としてそれをそのまま使い、ディスクからの
-- 再読み込み(filereadableのチェックを含む)を一切行わない(省略時は従来通りディスクから読む)。
function M.insert_template_tasks(name, base_time, placeholder_values, lines)
	local data_dir = config.get("data_dir")

	if not lines then
		local file = template_path(data_dir, name)
		if vim.fn.filereadable(file) == 0 then
			vim.notify(string.format("[gtodo-md] template not found: %s", name), vim.log.levels.ERROR)
			return false
		end
		lines = io_mod.read_lines(file)
	end

	local tasks = M.extract_task_lines(lines, base_time, placeholder_values)
	if #tasks == 0 then
		vim.notify(string.format("[gtodo-md] no tasks found in template: %s", name), vim.log.levels.WARN)
		return false
	end

	local inbox_path = data_dir .. "/inbox.md"
	local inbox_lines = io_mod.read_lines(inbox_path)
	vim.list_extend(inbox_lines, tasks)

	local ok, err = pcall(io_mod.write_lines, inbox_path, inbox_lines)
	if not ok then
		vim.notify(string.format("[gtodo-md] failed to write inbox.md: %s (%s)", inbox_path, err), vim.log.levels.ERROR)
		return false
	end

	return true
end

-- edit_template が open_float 経由で開いたバッファが生きたまま移動先だけを変えると、
-- 次に WinLeave が発火した際バッファスコープの自動 :write が旧パスへファイルを
-- 復活させてしまう(CLAUDE.md の ui/float.lua の項参照)。移動前にバッファを解放する。
-- 未保存の変更(dirty)があれば nvim_buf_delete(force=false)がVim標準の挙動として
-- 自然に失敗するため、dirty判定を自前実装する必要はない。バッファが無ければ
-- 何もせず成功扱いにする。
--
-- move_template_file は src 側だけでなく dst 側のパスに対してもこの関数を呼ぶ
-- (同一プロセス内に限る)。dst に「ファイルは無いがバッファだけが残っている」
-- ケース(以前のアーカイブ/復元サイクルの生き残り)を放置すると、移動でその
-- パスに新しい内容を書いた直後、残っていたバッファの WinLeave 自動保存が
-- 古い内容で上書きし、操作が無警告で巻き戻る。
--
-- 既知の残存リスク: この関数が見えるのは自プロセスのバッファのみで、他の
-- Neovimインスタンスが同じパスをフロート編集中でも検知できない(daily.luaの
-- 複数インスタンス運用と同様、Neovimにはプロセスを跨いだバッファの可視性が無い)。
-- そちらの経路は本関数では防げず、既知の残存リスクとして受容する
-- (logic/due.luaのcheck_dues冒頭コメントと同種の割り切り)。
local function release_template_buffer(path)
	local buf = io_mod.find_buf(path)
	if not buf then
		return true
	end
	local ok = pcall(vim.api.nvim_buf_delete, buf, { force = false })
	return ok
end

-- archive_template_file/restore_template_file共通の「衝突チェック→フロートバッファ
-- 解放→移動」。src/dstどちらの方向かは呼び出し元がパスとして決める。
--   -> (false, "notfound")          src が存在しない
--   -> (false, "collision")         dst に既に同名ファイルが存在する
--   -> (false, "buffer_dirty")      src/dst いずれかに未保存のバッファが残っている
--   -> (false, "ensure_dir_failed") dst の親ディレクトリを作成できなかった
--   -> (false, "move_failed")       上記以外の移動失敗(I/Oエラー等)
--   -> (true, nil)                  移動成功
--
-- 事前の filereadable(dst) チェックは「よくある衝突」を早期に弾き、その場合は
-- src 側バッファに一切触れないようにするための高速経路にすぎない。実際の
-- 衝突防止はここではなく io_mod.move_file_no_replace が dst を "wx"(O_EXCL) で
-- 確保することで保証する — 素朴な check-then-act だと、このチェックと実際の
-- 移動の間に他プロセスが dst へ新規ファイルを作成した場合、move_file の
-- 無条件上書き契約と組み合わさってその新規ファイルを無警告で消失させてしまう。
local function move_template_file(src, dst)
	if vim.fn.filereadable(src) == 0 then
		return false, "notfound"
	end
	if vim.fn.filereadable(dst) ~= 0 then
		return false, "collision"
	end
	if not release_template_buffer(src) then
		return false, "buffer_dirty"
	end
	if not release_template_buffer(dst) then
		return false, "buffer_dirty"
	end
	if not utils_mod.ensure_dir(vim.fn.fnamemodify(dst, ":h")) then
		return false, "ensure_dir_failed"
	end
	local ok, err = io_mod.move_file_no_replace(src, dst)
	if not ok then
		if err == "EEXIST" then
			return false, "collision"
		end
		return false, "move_failed"
	end
	return true, nil
end

-- テンプレートをアーカイブする(templates/<name>.md -> templates/archive/<name>.md)。
function M.archive_template_file(name)
	local data_dir = config.get("data_dir")
	return move_template_file(template_path(data_dir, name), archived_template_path(data_dir, name))
end

-- アーカイブ済みテンプレートを復元する。archive_template_file と対称の操作。
function M.restore_template_file(name)
	local data_dir = config.get("data_dir")
	return move_template_file(archived_template_path(data_dir, name), template_path(data_dir, name))
end

local function notify_move_failure(action, name, reason)
	if reason == "notfound" then
		vim.notify(string.format("[gtodo-md] template not found: %s", name), vim.log.levels.ERROR)
	elseif reason == "collision" then
		vim.notify(
			string.format("[gtodo-md] a template named '%s' already exists at the destination", name),
			vim.log.levels.ERROR
		)
	elseif reason == "buffer_dirty" then
		vim.notify(
			string.format("[gtodo-md] template '%s' has unsaved changes; save or discard them first", name),
			vim.log.levels.ERROR
		)
	elseif reason == "ensure_dir_failed" then
		vim.notify(string.format("[gtodo-md] failed to create directory for template '%s'", name), vim.log.levels.ERROR)
	else
		vim.notify(
			string.format("[gtodo-md] failed to %s template '%s': %s", action, name, tostring(reason)),
			vim.log.levels.ERROR
		)
	end
end

-- テンプレートを選んでアーカイブする。無テストの理由は edit_template と同じ。
function M.archive_template()
	local templates = M.list_templates()
	if #templates == 0 then
		vim.notify("[gtodo-md] No templates found. Create one first.", vim.log.levels.WARN)
		return
	end

	vim.ui.select(templates, { prompt = "Archive Template:" }, function(choice)
		if not choice then
			return
		end
		local ok, reason = M.archive_template_file(choice)
		if not ok then
			notify_move_failure("archive", choice, reason)
			return
		end
		vim.notify(string.format("[gtodo-md] Archived template '%s'", choice), vim.log.levels.INFO)
	end)
end

-- アーカイブ済みテンプレートを選んで復元する。無テストの理由は archive_template と同じ。
function M.restore_template()
	local archived = M.list_archived_templates()
	if #archived == 0 then
		vim.notify("[gtodo-md] No archived templates found.", vim.log.levels.WARN)
		return
	end

	vim.ui.select(archived, { prompt = "Restore Template:" }, function(choice)
		if not choice then
			return
		end
		local ok, reason = M.restore_template_file(choice)
		if not ok then
			notify_move_failure("restore", choice, reason)
			return
		end
		vim.notify(string.format("[gtodo-md] Restored template '%s'", choice), vim.log.levels.INFO)
	end)
end

-- テンプレートの新規作成/既存編集(フロートウィンドウでファイルを開く)。
-- vim.ui.select/vim.ui.input を使う対話的なオーケストレーションのため無テスト
-- (ui/prompt.lua と同じ既存の慣習に倣う)。
function M.edit_template()
	local sentinel = "New Template..."
	local options = { sentinel }
	vim.list_extend(options, M.list_templates())

	local function format_item(item)
		return item == sentinel and item or M.label(item)
	end
	vim.ui.select(options, { prompt = "Select Template:", format_item = format_item }, function(choice)
		if not choice then
			return
		end

		local data_dir = config.get("data_dir")

		if choice == sentinel then
			vim.ui.input({ prompt = "New Template Name: " }, function(input_name)
				if not input_name or vim.trim(input_name) == "" then
					return
				end
				local name = vim.trim(input_name)
				if not M.ensure_template_file(name) then
					return
				end
				local path = template_path(data_dir, name)
				require("gtodo-md.ui.float").open_float(path, "Template: " .. name)
			end)
			return
		end

		local path = template_path(data_dir, choice)
		require("gtodo-md.ui.float").open_float(path, "Template: " .. choice)
	end)
end

-- テンプレートを選んで inbox.md へタスクを挿入する。無テストの理由は edit_template と同じ。
function M.insert_template()
	local templates = M.list_templates()
	if #templates == 0 then
		vim.notify("[gtodo-md] No templates found. Create one first.", vim.log.levels.WARN)
		return
	end

	vim.ui.select(templates, { prompt = "Select Template:", format_item = M.label }, function(choice)
		if not choice then
			return
		end

		local data_dir = config.get("data_dir")
		local path = template_path(data_dir, choice)
		local lines = io_mod.read_lines(path)
		local placeholder_names = M.list_placeholder_names(lines)
		-- フロントマターの values: に書いた値を、尋ねるときの初期値にする(定期タスクが自動で作るときに使う値)。
		local defaults = recurring_logic.read_definition(lines).values

		-- テンプレートは繰り返し使い回すため、due:の相対指定を「挿入した瞬間の実日付」
		-- ではなくユーザーが選んだ基準日から解決したい。この入力自体は常に実際の今日を
		-- 基準に解決する(基準日を選ぶための入力に、さらに別の基準日は無い)。
		local function prompt_base_date(values)
			vim.ui.input({ prompt = "Base Date (today, +3d, 2026-08-20, ...): ", default = "today" }, function(input)
				if not input then
					return
				end
				local trimmed = vim.trim(input)
				if trimmed == "" then
					trimmed = "today"
				end
				local resolved_date = utils_mod.normalize_due_input(trimmed)
				if not resolved_date then
					vim.notify("[gtodo-md] Invalid base date: " .. input, vim.log.levels.ERROR)
					return
				end
				local base_time = utils_mod.date_to_time(resolved_date)

				-- 失敗時(テンプレ不在/タスク0件)は insert_template_tasks 側で通知済みのため、
				-- ここでは成功時のみ通知する。
				-- lines は既にこの関数の冒頭で読み込み済みのため、ここで渡してディスクの
				-- 二重読み込みを避ける(バグ2)。
				if M.insert_template_tasks(choice, base_time, values, lines) then
					vim.notify(
						string.format("[gtodo-md] Inserted tasks from template '%s' into inbox.md", choice),
						vim.log.levels.INFO
					)
				end
			end)
		end

		-- vim.ui.input は非同期のため、複数のプレースホルダーはループではなく再帰の
		-- チェインで1つずつ順番に尋ねる。全て尋ね終えたら base_time の入力へ進む。
		local function prompt_placeholders(names, index, values)
			local name = names[index]
			if not name then
				prompt_base_date(values)
				return
			end
			vim.ui.input({
				prompt = "Value for {{" .. name .. "}} (blank to omit): ",
				default = defaults[name],
				completion = require("gtodo-md.ui.complete").for_placeholder(name),
			}, function(input)
				if input == nil then
					-- キャンセル(Esc)はbase_date入力時と同じく全体を中断する。
					return
				end
				local value, err = M.normalize_placeholder_value(name, input)
				if not value then
					-- 直せるように、同じプレースホルダーを尋ね直す。
					vim.notify("[gtodo-md] " .. err, vim.log.levels.WARN)
					prompt_placeholders(names, index, values)
					return
				end
				if value ~= "" then
					values[name] = value
				end
				prompt_placeholders(names, index + 1, values)
			end)
		end

		if #placeholder_names > 0 then
			prompt_placeholders(placeholder_names, 1, {})
		else
			prompt_base_date({})
		end
	end)
end

return M
