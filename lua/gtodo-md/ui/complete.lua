-- 入力欄 (vim.ui.input / snacks.input) の Tab 補完。
--
-- 待ち先・分割のプロジェクト・テンプレートの {{project}}/{{context}}・ピッカーが無いときの検索の
-- 入力で、使われている値を候補に出す。vim.ui.input の completion に M.PROJECT などを渡す。
--
-- 補完関数の受け取り方は入力欄によって違う: 組み込みの input() は入力全体を ArgLead に渡して
-- 入力全体を候補で置き換え、snacks.input は最後の語だけを渡してその語だけを置き換える。
-- どちらでも同じ結果になるよう、ArgLead の最後の語を補完し、その前の部分を付けて返す。
local M = {}

local config = require("gtodo-md.config")
local io_mod = require("gtodo-md.io")
local task_mod = require("gtodo-md.task")

-- タスクの追加・編集で選べるコンテキスト (使われていなくても候補に出す)。
M.DEFAULT_CONTEXTS = { "@15", "@30", "@60", "@long" }

M.PROJECT = "customlist,v:lua.require'gtodo-md.ui.complete'.projects"
M.CONTEXT = "customlist,v:lua.require'gtodo-md.ui.complete'.contexts"
M.WAIT = "customlist,v:lua.require'gtodo-md.ui.complete'.waits"
M.SEARCH = "customlist,v:lua.require'gtodo-md.ui.complete'.search"

-- タスクで使われている値 (inbox.md・todo.md・done.md。未保存の編集も含めて読む)。
local function used(key)
	local values = {}
	local data_dir = config.get("data_dir")
	for _, name in ipairs({ "inbox.md", "todo.md", "done.md" }) do
		for _, line in ipairs(io_mod.read_lines(data_dir .. "/" .. name)) do
			local task = task_mod.parse(line)
			local value = task and task[key]
			if value and value ~= "" then
				values[value] = true
			end
		end
	end
	return values
end

local function sorted_keys(set)
	local list = vim.tbl_keys(set)
	table.sort(list)
	return list
end

-- 使われているプロジェクトと projects/*.md の名前 (アーカイブしたものは除く。Neovim 版の選択・gtodo と同じ)。
local function project_candidates()
	local project = require("gtodo-md.ui.project")
	local set = used("project")
	for _, tag in ipairs(project.list_active_project_tags()) do
		set[tag] = true
	end
	for _, tag in ipairs(project.list_archived_project_tags()) do
		set[tag] = nil
	end
	return sorted_keys(set)
end

-- 使われているコンテキストと既定のもの (`@` を除いた名前)。
local function context_candidates()
	local set = {}
	for ctx in pairs(used("context")) do
		set[(ctx:gsub("^@", ""))] = true
	end
	for _, ctx in ipairs(M.DEFAULT_CONTEXTS) do
		set[(ctx:gsub("^@", ""))] = true
	end
	return sorted_keys(set)
end

-- arg_lead の最後の語で始まる候補を、その前の部分を付けて返す (大文字小文字は区別しない)。
-- sigil (`+`/`@`) は、候補の前に打ってもよい記号 (打っていれば残し、打っていなければ付けない)。
local function complete_last_word(arg_lead, candidates, sigil)
	local head, word = arg_lead:match("^(.-)(%S*)$")
	local mark = ""
	if sigil and word:sub(1, 1) == sigil then
		mark, word = sigil, word:sub(2)
	end
	local typed = word:lower()
	local out = {}
	for _, c in ipairs(candidates) do
		if c:lower():sub(1, #typed) == typed then
			table.insert(out, head .. mark .. c)
		end
	end
	return out
end

function M.projects(arg_lead)
	return complete_last_word(arg_lead, project_candidates(), "+")
end

function M.contexts(arg_lead)
	return complete_last_word(arg_lead, context_candidates(), "@")
end

function M.waits(arg_lead)
	return complete_last_word(arg_lead, sorted_keys(used("wait")), nil)
end

-- 検索の入力。最後の語が `+` か `@` で始まるときだけ、プロジェクト・コンテキストを補完する。
function M.search(arg_lead)
	local sigil = arg_lead:match("(%S)%S*$")
	if sigil == "+" then
		return M.projects(arg_lead)
	elseif sigil == "@" then
		return M.contexts(arg_lead)
	end
	return {}
end

-- テンプレートのプレースホルダーの入力の補完 (`{{project}}`/`{{context}}` だけ)。
function M.for_placeholder(name)
	if name == "project" then
		return M.PROJECT
	elseif name == "context" then
		return M.CONTEXT
	end
	return nil
end

return M
