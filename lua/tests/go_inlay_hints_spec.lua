describe('go.nvim inlay hints scoping', function()
  local orig_get_client_by_id
  local orig_get_clients
  local bufs = {}

  before_each(function()
    orig_get_client_by_id = vim.lsp.get_client_by_id
    orig_get_clients = vim.lsp.get_clients
    vim.g._lsp_enabled_inlay_hint = nil
    bufs = {}
  end)

  after_each(function()
    vim.lsp.get_client_by_id = orig_get_client_by_id
    vim.lsp.get_clients = orig_get_clients
    vim.g._lsp_enabled_inlay_hint = nil
    for _, buf in ipairs(bufs) do
      if vim.api.nvim_buf_is_valid(buf) then
        vim.lsp.inlay_hint.enable(false, { bufnr = buf })
        vim.api.nvim_buf_delete(buf, { force = true })
      end
    end
  end)

  local function make_buf(ft)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].filetype = ft
    table.insert(bufs, buf)
    return buf
  end

  it('does not enable inlay hints globally or for non-go buffers on setup', function()
    local go_buf = make_buf('go')
    local lua_buf = make_buf('lua')

    local clients = {
      [101] = {
        id = 101,
        name = 'gopls',
        supports_method = function(_, method)
          return method == 'textDocument/inlayHint'
        end,
      },
      [102] = {
        id = 102,
        name = 'lua_ls',
        supports_method = function(_, method)
          return method == 'textDocument/inlayHint'
        end,
      },
    }

    vim.lsp.get_client_by_id = function(id)
      return clients[id]
    end
    vim.lsp.get_clients = function()
      return {}
    end

    require('go').setup({
      lsp_cfg = false,
      diagnostic = false,
      lsp_inlay_hints = { enable = true },
    })

    assert.is_false(vim.lsp.inlay_hint.is_enabled())
    assert.is_false(vim.lsp.inlay_hint.is_enabled({ bufnr = lua_buf }))

    vim.api.nvim_exec_autocmds('LspAttach', {
      buffer = lua_buf,
      data = { client_id = 102 },
    })
    assert.is_false(vim.lsp.inlay_hint.is_enabled({ bufnr = lua_buf }))
    assert.is_false(vim.lsp.inlay_hint.is_enabled())

    vim.api.nvim_exec_autocmds('LspAttach', {
      buffer = go_buf,
      data = { client_id = 101 },
    })
    assert.is_true(vim.lsp.inlay_hint.is_enabled({ bufnr = go_buf }))
    assert.is_false(vim.lsp.inlay_hint.is_enabled({ bufnr = lua_buf }))
    assert.is_false(vim.lsp.inlay_hint.is_enabled())
  end)

  it('enables inlay hints for already-attached go buffers when setup runs late', function()
    local go_buf = make_buf('go')
    local cpp_buf = make_buf('cpp')

    local gopls = {
      id = 201,
      name = 'gopls',
      supports_method = function(_, method)
        return method == 'textDocument/inlayHint'
      end,
      request = function() end,
      is_stopped = function()
        return false
      end,
    }
    local clangd = {
      id = 202,
      name = 'clangd',
      supports_method = function(_, method)
        return method == 'textDocument/inlayHint'
      end,
      request = function() end,
      is_stopped = function()
        return false
      end,
    }

    vim.lsp.get_clients = function(filter)
      if filter and filter.bufnr == go_buf then
        return { gopls }
      elseif filter and filter.bufnr == cpp_buf then
        return { clangd }
      end
      return {}
    end

    require('go').setup({
      lsp_cfg = false,
      diagnostic = false,
      lsp_inlay_hints = { enable = true },
    })

    assert.is_true(vim.lsp.inlay_hint.is_enabled({ bufnr = go_buf }))
    assert.is_false(vim.lsp.inlay_hint.is_enabled({ bufnr = cpp_buf }))
    assert.is_false(vim.lsp.inlay_hint.is_enabled())
  end)
end)
