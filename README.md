# ansible-workstation

以單一、冪等的 Ansible playbook 重建 **Kubuntu 26.04(Resolute Raccoon,KDE Plasma 6 / Wayland)**
桌機的完整開發與日常工作環境。

- 目標機:`localhost`(`connection: local`),以 `target_user` 本人於桌面 session 內執行
- 版本釘選:全部集中於 `vars/main.yml`(2027-01-01 對上游逐一查核)
- 冪等性:重複執行應為 `changed=0`(apt 快取過期與 handler 提示除外)

## 目錄結構

```
~/ansible-workstation/
├── ansible.cfg / inventory.ini / playbook.yml / README.md / .gitignore
├── vars/main.yml          # 唯一需要日常維護的檔案(版本、URL、雜湊、金鑰指紋、清單)
├── tasks/
│   ├── apt.yml            # tags: apt      repo×8 + 基礎套件 + 上游應用 + OpenJDK 25 + nvim(/opt)
│   ├── ime.yml            # tags: ime      fcitx5 + 小麥注音 + KWin Wayland 虛擬鍵盤
│   ├── dev.yml            # tags: dev      LazyVim(本機來源)+ 自訂腳本 → /usr/local/bin
│   ├── appimage.yml       # tags: appimage LocalSend / Beeper → ~/Applications + .desktop
│   ├── desktop.yml        # tags: desktop  SDDM drop-in / kdeglobals 終端機 / keyd(閘控)
│   ├── extra.yml          # tags: extra    群組 / Node 26 / Docker / uv / pnpm / Nerd Font / PATH / gitconfig
│   ├── opencode.yml       # tags: opencode @opencode/cli + 設定移植 + npm ci
│   └── secrets.yml        # tags: secrets  ~/.ssh 框架 / 權限修正 / manual|vault 雙模式
├── templates/             # gitconfig / ssh_config / keyd / sddm / fcitx5_profile / java.sh / appimage.desktop
└── files/
    ├── nvim/              # 已預填(rsync 自 ~/.config/nvim,含 lazy-lock.json)
    ├── opencode/          # 已預填(rsync 自 ~/.config/opencode,排除 jsonc / node_modules / service.json / bun.lock)
    └── scripts/           # 自訂腳本 → /usr/local/bin(0755);目前空
```

## 模組相依(單獨跑 `--tags` 前先看這裡)

| 模組 | 相依 |
|---|---|
| apt | 無(根基) |
| ime | apt(mcbopomofo PPA) |
| dev | apt(wl-clipboard、rsync) |
| appimage | apt(libfuse2t64、desktop-file-utils) |
| desktop | 無 |
| extra | apt(docker / nodesource repo) |
| opencode | extra(Node/npm)+ apt(jq) |
| secrets | 無 |

## Bootstrap(新機雞生蛋問題)

```bash
sudo apt install ansible        # ansible-core ≥ 2.15,滿足 deb822_repository
# 或(偏好 uv 者):uv self update && uv tool install ansible
```

## 預填狀態

**已完成**(實作時自現行機器移植):
- `files/nvim/` ← `~/.config/nvim`(LazyVim 設定,含 `lazy-lock.json`)
- `files/opencode/` ← `~/.config/opencode` 全套設定(見上;`opencode.jsonc` 空殼刻意不移植,
  順手消除 json/jsonc 並存的模糊性)
- `vars/main.yml`:git 身份、`ssh_hosts`(5 台主機)、`fcitx5_default_im: mcbopomofo`

**仍待你處理**:
- `files/scripts/`:放入自訂腳本(現行 `/usr/local/bin` 僅有 `ollama` 執行檔,未納入)
- 私有遠端:`git remote add origin <url> && git push -u origin main`
- (視需要)`ansible-vault create vars/vault.yml`(格式見下)

## 執行

```bash
cd ~/ansible-workstation

# 1. 語法檢查
ansible-playbook --syntax-check playbook.yml

# 2. 預覽(-K 輸入 sudo 密碼)
ansible-playbook --check --diff playbook.yml -K

# 3. 實跑
ansible-playbook playbook.yml -K

# 4. 冪等驗證:再跑一次,期望 changed=0
ansible-playbook playbook.yml -K

# 5. 單模組
ansible-playbook playbook.yml -K --tags ime
ansible-playbook playbook.yml -K --tags apt,extra
ansible-playbook --list-tags playbook.yml

# 6. vault
ansible-vault create vars/vault.yml
ansible-playbook playbook.yml -K --ask-vault-pass
```

### `--check` 的限制
`get_url` / `unarchive` / `synchronize` 在 check 模式只回報 would change,不會真的下載;
`command` 類任務(kwriteconfig6 等)預設跳過。`--check` 供模組級差異預覽,不等於完整演練。

## vault 格式(`vars/vault.yml`)

```yaml
vault:
  ssh_keys:
    id_ed25519: |
      -----BEGIN OPENSSH PRIVATE KEY-----
      ...(整檔由 ansible-vault 加密,嚴禁明文入 repo)
      -----END OPENSSH PRIVATE KEY-----
```

kdbx 類二進位檔:先放入 `files/secrets/`(已 gitignore),執行
`ansible-vault encrypt files/secrets/keepassxc.kdbx`,再於 `secrets_vault_files` 登記
`{src: files/secrets/keepassxc.kdbx, dest: Documents/keepassxc.kdbx}`——`copy` 對 vault
加密檔透明解密。

## 驗證清單(逐模組)

```bash
# apt
nvim --version                  # 期望 0.13.0(NVIM v0.13.0)
java -version                   # 期望 25.x
tailscale status                # 登入後
systemctl --user is-active syncthing   # active
# ime(登出/登入後)
journalctl --user -b | grep 'native input method protocol'   # 期望「: 1」
# dev
nvim                            # LazyVim 正常起動;+register 剪貼簿互通
# appimage
ls -l ~/Applications/*.AppImage
# desktop
kreadconfig6 --file kdeglobals --group General --key TerminalService   # org.kde.konsole.desktop
# extra
groups                          # 含 docker / video / render / dialout(重新登入後)
docker run --rm hello-world
uv --version && pnpm --version && node --version
fc-list | grep -i 'JetBrains.*Nerd'
# opencode
opencode --version              # 期望 2.7.0
opencode auth login             # 手動
# secrets
ssh raspi                       # 任一 ssh_hosts 主機
```

## 日常維護

- **升級版本**:改 `vars/main.yml` 對應 `*_version`(與 `*_checksum`),重跑。
  nvim 有版本標記,自動換版 + symlink 原子切換;uv/pnpm 有版本隔離 staging 目錄。
- **新增 AppImage**:`appimages` 加一筆(name / url / filename / description / checksum / categories)。
- **新增 repo**:`apt_repositories` 加一筆(金鑰 URL + deb822 四元組)。
- **新增 SSH 主機**:`ssh_hosts` 加一筆。
- **啟用 keyd**:`keyd_manage: true` + `keyd_extra` 填綁定;handler 自動 restart。
- **改用發行版 Node**:`node_install_method: apt`(resolute 內建 nodejs 22.22.1)。

## 設計註記(偏離直覺、值得知道的事)

1. **Dolphin「開啟終端機」讀 `kdeglobals [General]`**(TerminalApplication / TerminalService),
   不是 `dolphinrc`——KDE 原始碼 `dolphinmainwindow.cpp` 佐證;F4 內嵌終端機不受此設定影響。
2. **KWin Wayland**:InputMethod 必須指向 `fcitx5-wayland-launcher.desktop`(不可寫
   `org.fcitx.Fcitx5.desktop` 或 D-Bus 名);`im-config -n none` 避免雙重啟動;
   `GTK_IM_MODULE` / `QT_IM_MODULE` 刻意不設(與 KWin text-input-v3 衝突,Electron 系受害)。
3. **NodeSource 2023+ 統一使用 `nodistro` suite**(不分發行版;`resolute` suite 不存在);
   `node_26.x` = Active LTS。
4. **opencode V1 相容欄位**(`provider`)依官方遷移文件持續受支援(V2 in-memory 正規化),
   現代化非必要;建議在 opencode 內請其遷移。劇本僅提供 `opencode_modernize_provider` 開關(預設關閉)。
5. **Beeper** 官方未提供 AppImage 簽章雜湊;首次下載後可 `sha256sum` 補記於 vars。
6. **安全**:`docker` 群組等同 root 權限;`vars/vault.yml`、`files/secrets/`、`*.kdbx` 已 gitignore;
   PPA 金鑰以指紋釘選(anti-TOFU);所有下載(除 Beeper)帶 sha256 驗證。
7. **session/auth 永不移植**:opencode 狀態位於 `~/.local/share/opencode`,屬資料非設定。
