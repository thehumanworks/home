{ pkgs, ... }:
{
  programs.neovim = {
    enable = true;
    defaultEditor = true;
    plugins = with pkgs.vimPlugins; [
      catppuccin-nvim
      mini-pick
    ];
    initLua = ''
      vim.cmd.colorscheme('catppuccin-mocha')
      vim.opt.expandtab = true
      vim.opt.shiftwidth = 2
      vim.opt.softtabstop = -1
      vim.opt.ignorecase = true
      vim.opt.smartcase = true
      vim.opt.breakindent = true
      vim.opt.shortmess:append('I')
      if vim.fn.has('clipboard') == 1 then
        vim.opt.clipboard = 'unnamedplus'
      end

      local pick = require('mini.pick')
      pick.setup({
        source = { show = pick.default_show },
        window = { config = function()
          return { width = math.min(80, vim.o.columns - 4) }
        end },
      })
      vim.keymap.set('n', '<Space>f', pick.builtin.files)
      vim.keymap.set('n', '<Space>/', pick.builtin.grep_live)
      vim.keymap.set('n', '<Space>b', pick.builtin.buffers)
    '';
  };
}
