local M = {}
local checked_clients = {}

local function result_error(result)
  if result.code == 0 then
    return
  end
  if result.code == 124 then
    return 'Workspace check timed out after 10 seconds.'
  end
  local message = vim.trim(result.stderr or '')
  if message == '' then
    message = 'go list -m exited with code ' .. result.code
  end
  return message
end

local function run(root, client, callback)
  local config = client and client.config or {}
  local env = vim.tbl_extend('force', config.cmd_env or {}, vim.tbl_get(config, 'settings', 'gopls', 'env') or {})
  local go = _GO_NVIM_CFG and _GO_NVIM_CFG.go or 'go'
  local ok, process = pcall(vim.system, { go, 'list', '-m' }, {
    cwd = root,
    env = env,
    text = true,
    timeout = 10000,
  }, callback)
  if not ok then
    return nil, tostring(process)
  end
  return process
end

local function check_client(client)
  local root = client.config.root_dir
  if checked_clients[client.id] or type(root) ~= 'string' or root == '' then
    return
  end
  checked_clients[client.id] = true
  local _, err = run(
    root,
    client,
    vim.schedule_wrap(function(result)
      local message = result_error(result)
      if message then
        vim.notify('go.nvim: gopls workspace check failed in ' .. root .. ':\n' .. message, vim.log.levels.ERROR)
      end
    end)
  )
  if err then
    vim.notify('go.nvim: unable to check gopls workspace in ' .. root .. ':\n' .. err, vim.log.levels.ERROR)
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup('GoWorkspaceCheck', { clear = true })
  if not _GO_NVIM_CFG.lsp_workspace_check then
    return
  end
  vim.api.nvim_create_autocmd('LspAttach', {
    group = group,
    callback = function(args)
      local client = vim.lsp.get_client_by_id(args.data.client_id)
      if client and client.name == 'gopls' then
        check_client(client)
      end
    end,
  })
  for _, client in ipairs(vim.lsp.get_clients({ name = 'gopls' })) do
    check_client(client)
  end
end

function M.health()
  local health = vim.health
  health.start('Go workspace')
  local clients = vim.lsp.get_clients({ name = 'gopls' })
  if #clients == 0 then
    local root = vim.fs.root(0, { 'go.work', 'go.mod' }) or vim.fs.root(vim.fn.getcwd(), { 'go.work', 'go.mod' })
    if not root then
      health.info('No Go module or workspace found in the current project.')
      return
    end
    clients = { { config = { root_dir = root } } }
  end
  for _, client in ipairs(clients) do
    local root = client.config.root_dir
    if type(root) == 'string' and root ~= '' then
      local process, err = run(root, client)
      if process then
        err = result_error(process:wait())
      end
      if err then
        health.error('Workspace check failed in ' .. root .. ':\n' .. err)
      else
        health.ok('go list -m succeeded in ' .. root)
      end
    else
      health.info('gopls has no project root; workspace check skipped.')
    end
  end
end

return M
