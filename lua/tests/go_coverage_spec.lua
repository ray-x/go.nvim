local eq = assert.are.same
local cur_dir = vim.fn.expand('%:p:h')
local busted = require('plenary/busted')

describe('should read coveragefile', function()
  -- vim.fn.readfile('minimal.vim')
  -- vim.fn.writefile(vim.fn.readfile('fixtures/fmt/hello.go'), name)
  local status = require('plenary.reload').reload_module('go.nvim')
  it('should read coverage file', function()
    --
    local path = cur_dir .. '/lua/tests/fixtures/coverage/coverage.out' -- %:p:h ? %:p
    print('test:' .. path)
    -- go.nvim may not auto loaded
    vim.cmd([[packadd go.nvim]])
    require('go').setup({
      trace = true,
      lsp_cfg = true,
      log_path = vim.fn.expand('$HOME') .. '/.cache/nvim/gonvim.log',
    })

    local cover = require('go.coverage')
    local result = cover.read_cov(path)

    -- print(vim.inspect(result))
    local n = 'branch.go'
    local range = { ['end'] = { character = 13, line = 4 }, start = { character = 27, line = 3 } }

    eq(result[n][1].file, 'github.com/go.nvim/branch.go')
    eq(result[n][1].range, range)
    eq(result[n].file_lines, 9)
    eq(result[n].file_covered, 4)

    range = { ['end'] = { character = 13, line = 11 }, start = { character = 2, line = 11 } }
    eq(result[n][3].range, range)
    eq(result.total_lines, 9)
    eq(result.total_covered, 4)
    -- eq(result[n][1], "github.com/go.nvim/branch.go")
  end)
  it('should generate sign list', function()
    --
    local path = cur_dir .. '/lua/tests/fixtures/coverage/coverage.out' -- %:p:h ? %:p
    print('test:' .. path)
    -- go.nvim may not auto loaded
    vim.cmd([[packadd go.nvim]])
    require('go').setup({
      trace = true,
      lsp_cfg = true,
      log_path = vim.fn.expand('$HOME') .. '/.cache/nvim/gonvim.log',
      gocoverage_sign = '|',
    })

    local cover = require('go.coverage')
    cover.highlight()

    local coverage = {
      {
        covered = 1,
        file = 'github.com/go.nvim/branch.go',
        filename = 'branch.go',
        num = 1,
        range = { ['end'] = { character = 13, line = 4 }, start = { character = 27, line = 3 } },
      },
      {
        covered = 1,
        file = 'github.com/go.nvim/branch.go',
        filename = 'branch.go',
        num = 1,
        range = { ['end'] = { character = 13, line = 7 }, start = { character = 2, line = 7 } },
      },
    }

    local result = cover.add(1, coverage)
    print(vim.inspect(result))
    local sign = {
      buffer = 1,
      group = 'gocoverage_ns',
      id = 3,
      lnum = 3,
      name = 'goCoverageCovered',
      priority = 7,
    }
    eq(result[1], sign)
    -- eq(result[n][1], "github.com/go.nvim/branch.go")
  end)

  local function signs(file)
    local placed = vim.fn.sign_getplaced(vim.fn.bufnr(file), { group = 'gocoverage_ns' })[1].signs
    return vim.tbl_map(function(s)
      return s.lnum .. ' ' .. s.name
    end, placed)
  end

  it('should not mix files with the same name', function()
    require('go').setup({ lsp_cfg = false })
    local cover = require('go.coverage')
    cover.setup()
    local dir = vim.fn.resolve(vim.fn.tempname())
    local root, a, b = dir .. '/util.go', dir .. '/a/util.go', dir .. '/b/util.go'
    for _, f in ipairs({ root, a, b }) do
      vim.fn.mkdir(vim.fs.dirname(f), 'p')
      vim.fn.writefile({ 'package util', '', 'func F() int {', '\treturn 1', '}', '', 'func G() int {', '\treturn 2', '}' }, f)
    end
    vim.fn.writefile({ 'module example.com/m // comment', '', 'go 1.24' }, dir .. '/go.mod')
    vim.fn.writefile({
      'mode: set',
      'example.com/m/a/util.go:3.14,5.2 1 1',
      'example.com/m/b/util.go:7.14,9.2 1 0',
    }, dir .. '/cover.cov')

    local cwd = vim.fn.getcwd()
    vim.cmd.cd(dir)
    vim.cmd.edit(a)
    vim.cmd.split(b)
    cover.read_cov(dir .. '/cover.cov')
    eq({ '3 goCoverageCovered', '4 goCoverageCovered', '5 goCoverageCovered' }, signs(a))
    eq({ '7 goCoverageUncovered', '8 goCoverageUncovered', '9 goCoverageUncovered' }, signs(b))
    -- not in the profile
    vim.cmd.edit(root)
    eq({}, signs(root))
    -- signs also show up in a file opened later, unless they are switched off
    vim.cmd('bwipeout! ' .. a)
    vim.cmd.edit(a)
    eq({ '3 goCoverageCovered', '4 goCoverageCovered', '5 goCoverageCovered' }, signs(a))
    cover.remove_all()
    vim.cmd('bwipeout! ' .. a)
    vim.cmd.edit(a)
    eq({}, signs(a))
    -- also if no Go file is open when the profile is read
    vim.cmd('silent! only | silent! %bwipeout!')
    cover.read_cov(dir .. '/cover.cov')
    vim.cmd.edit(b)
    eq(3, #signs(b))
    vim.cmd('silent! only | silent! %bwipeout!')
    vim.cmd.cd(cwd)
    vim.fn.delete(dir, 'rf')
  end)
end)
