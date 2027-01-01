-- 啟用軟換行與視覺輔助
vim.opt_local.wrap = true
vim.opt_local.linebreak = true
vim.opt_local.breakindent = true

-- 設定換行後的開頭符號（可選）
vim.opt_local.showbreak = "↳ "

-- 針對此 Buffer 映射 gj/gk，以便在顯示行間移動
local opts = { noremap = true, silent = true, buffer = true }
vim.keymap.set("n", "j", "gj", opts)
vim.keymap.set("n", "k", "gk", opts)
