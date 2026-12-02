-- 入力欄 (vim.ui.input / snacks.input) の Tab 補完。
--
-- 待ち先・分割のプロジェクト・テンプレートの {{project}}/{{context}}・ピッカーが無いときの検索は、
-- 使われている値を打ち直すしかなかった。補完関数は、組み込みの input() からは入力全体を、
-- snacks.input からは最後の語だけを受け取るため、どちらでも同じ結果になることを確かめる。

local complete = require("gtodo-md.ui.complete")
local config = require("gtodo-md.config")

describe("ui.complete", function()
	local data_dir

	local function write(name, lines)
		vim.fn.mkdir(vim.fs.dirname(data_dir .. "/" .. name), "p")
		vim.fn.writefile(lines, data_dir .. "/" .. name)
	end

	before_each(function()
		data_dir = vim.fn.tempname()
		vim.fn.mkdir(data_dir, "p")
		config.setup({ data_dir = data_dir })
		write("inbox.md", { "# Inbox", "", "- [ ] 受信 +writing @office id:111111" })
		write("todo.md", {
			"# Todo",
			"",
			"## Today",
			"",
			"- [ ] 作業 +work id:aaaaaa",
			"",
			"## Next",
			"",
			"## Waiting",
			"",
			"- [ ] 返事 wait:bob id:bbbbbb",
			"",
			"## Someday",
		})
		write("done.md", { "# Done", "", "## 2026-11", "", "- [x] 昔 +legacy completed_at:2026-11-01 id:cccccc" })
		write("projects/garden.md", { "---", "title: 庭", "tag: garden", "status: active", "---" })
		write("projects/legacy.md", { "---", "title: 昔", "tag: legacy", "status: archived", "---" })
	end)

	after_each(function()
		for _, buf in ipairs(vim.api.nvim_list_bufs()) do
			if vim.api.nvim_buf_get_name(buf):find(data_dir, 1, true) then
				vim.api.nvim_buf_delete(buf, { force = true })
			end
		end
		vim.fn.delete(data_dir, "rf")
	end)

	it(
		"プロジェクトは使われているものと projects/*.md の名前 (アーカイブしたものは除く)",
		function()
			assert.are.same({ "garden", "work", "writing" }, vim.fn.getcompletion("", complete.PROJECT))
			assert.are.same({ "work", "writing" }, vim.fn.getcompletion("W", complete.PROJECT))
			-- 打った + は残し、前の空白も残す。
			assert.are.same({ " +work", " +writing" }, vim.fn.getcompletion(" +w", complete.PROJECT))
		end
	)

	it("コンテキストは使われているものと既定のもの", function()
		assert.are.same({ "office" }, vim.fn.getcompletion("o", complete.CONTEXT))
		assert.are.same({ "@15", "@30", "@60", "@long", "@office" }, vim.fn.getcompletion("@", complete.CONTEXT))
	end)

	it("待ち先は使われている wait: の値 (未保存の編集も含めて読む)", function()
		assert.are.same({ "bob" }, vim.fn.getcompletion("b", complete.WAIT))
		vim.cmd("edit " .. vim.fn.fnameescape(data_dir .. "/todo.md"))
		vim.api.nvim_buf_set_lines(0, -1, -1, false, { "- [ ] 新しい wait:carol" })
		assert.are.same({ "bob", "carol" }, vim.fn.getcompletion("", complete.WAIT))
	end)

	it(
		"入力全体を受け取っても最後の語だけを受け取っても、最後の語を補完する",
		function()
			-- 組み込みの input() は入力全体を渡し、入力全体を候補で置き換える。
			assert.are.same({ "x +work" }, vim.fn.getcompletion("x +wo", complete.PROJECT))
			-- snacks.input は最後の語だけを渡し、その語だけを置き換える。
			assert.are.same({ "+work" }, vim.fn.getcompletion("+wo", complete.PROJECT))
		end
	)

	it("検索は最後の語が + か @ で始まるときだけ補完する", function()
		assert.are.same({ "[ ] +garden" }, vim.fn.getcompletion("[ ] +g", complete.SEARCH))
		assert.are.same({ "+work @office" }, vim.fn.getcompletion("+work @of", complete.SEARCH))
		assert.are.same({}, vim.fn.getcompletion("+work ", complete.SEARCH))
		assert.are.same({}, vim.fn.getcompletion("wo", complete.SEARCH))
	end)

	it("組み込みの input() で Tab を押すと候補が入る", function()
		vim.api.nvim_feedkeys(vim.keycode("+wr<Tab><CR>"), "t", false)
		local result = vim.fn.input({ prompt = "> ", completion = complete.PROJECT })
		assert.are.equal("+writing", result)
	end)

	it("テンプレートは {{project}}・{{context}} だけを補完する", function()
		assert.are.equal(complete.PROJECT, complete.for_placeholder("project"))
		assert.are.equal(complete.CONTEXT, complete.for_placeholder("context"))
		assert.is_nil(complete.for_placeholder("who"))
	end)
end)
