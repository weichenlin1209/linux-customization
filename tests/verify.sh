#!/usr/bin/env bash
# =============================================================================
# tests/verify.sh — ansible-workstation 驗證套件
# 唯讀:不安裝、不改檔、不需 sudo。期望值全部讀自 vars/main.yml(單一真相源),
# 版本升級只改 vars,本腳本免改。
#
# 用法:
#   ./tests/verify.sh               # 靜態 + 功能驗證
#   ./tests/verify.sh --no-static   # 僅功能驗證
#
# 判定:PASS 通過;WARN = 需登出登入 / 圖形 session / 手動步驟,不計失敗;
#       FAIL 任一項 → 結束碼 1。
# 建議時點:ansible-playbook 實跑完成、且已登出登入一次後,於圖形 session 執行。
# 相依:bash、python3+PyYAML(裝 ansible 即有);kreadconfig6 等缺席時降為 WARN。
# =============================================================================
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VARS_FILE="$REPO/vars/main.yml"

# ---------- 輸出輔助 ----------
if [ -t 1 ]; then
  C_G=$'\e[32m'; C_R=$'\e[31m'; C_Y=$'\e[33m'; C_B=$'\e[1m'; C_0=$'\e[0m'
else
  C_G=''; C_R=''; C_Y=''; C_B=''; C_0=''
fi
PASS=0; FAIL=0; WARN=0
pass()  { PASS=$((PASS + 1)); printf ' %s✓%s %s\n' "$C_G" "$C_0" "$1"; }
fail()  { FAIL=$((FAIL + 1)); printf ' %s✗%s %s\n' "$C_R" "$C_0" "$1"; [ -n "${2:-}" ] && printf '      %s\n' "$2"; }
warn()  { WARN=$((WARN + 1)); printf ' %s⚠%s %s\n' "$C_Y" "$C_0" "$1"; [ -n "${2:-}" ] && printf '      %s\n' "$2"; }
have()  { command -v "$1" >/dev/null 2>&1; }
header() { printf '\n%s== %s ==%s\n' "$C_B" "$1" "$C_0"; }

case "${1:-}" in
  -h|--help) sed -n '3,17p' "$0"; exit 0 ;;
  --no-static) STATIC=0 ;;
  "") STATIC=1 ;;
  *) echo "未知參數:$1(--no-static|-h)"; exit 2 ;;
esac

[ "$(id -u)" -eq 0 ] && warn "以 root 執行:使用者層檢查(\$HOME)將失準,建議以一般使用者執行"

# ---------- 自 vars/main.yml 載入期望值(含簡易 {{ var }} 渲染)----------
eval "$(python3 - "$VARS_FILE" <<'PY'
import re, shlex, sys, yaml
d = yaml.safe_load(open(sys.argv[1]))
def render(v):
    if isinstance(v, str):
        return re.sub(r"{{ *([a-zA-Z_][a-zA-Z0-9_]*) *}}",
                      lambda m: str(render(d.get(m.group(1), ""))), v)
    return v
apps = {a["name"]: a for a in d["appimages"]}
vals = {
    "NVIM_METHOD":      d["nvim_install_method"],
    "NVIM_VERSION":     d["nvim_version"],
    "JAVA_MAJOR":       d["java_major_version"],
    "NODE_MAJOR":       d["node_major_version"],
    "NODE_METHOD":      d["node_install_method"],
    "PNPM_VERSION":     d["pnpm_version"],
    "UV_VERSION":       d["uv_version"],
    "OPENCODE_VERSION": d["opencode_version"],
    "REPO_NAMES":       " ".join(r["name"] for r in d["apt_repositories"]),
    "REPO_COUNT":       len(d["apt_repositories"]),
    "TERMINAL_APP":     d["terminal_application"],
    "TERMINAL_SVC":     d["terminal_service"],
    "KDE_VDESKTOPS":    d["kde_virtual_desktops"],
    "KDE_VROWS":        d["kde_virtual_desktop_rows"],
    "KDE_PANEL_HIDING": d["kde_panel_hiding"],
    "KWIN_IM":          d["fcitx5_wayland_launcher"],
    "IME_GTK":          "set" if d["ime_set_gtk_im_module"] else "unset",
    "IME_QT":           "set" if d["ime_set_qt_im_module"] else "unset",
    "GROUPS_WANT":      " ".join(d["extra_groups"]),
    "LOCALSEND_FILE":   apps["localsend"]["filename"],
    "BEEPER_FILE":      apps["beeper"]["filename"],
    "SSH_PATTERNS":     " ".join(h["pattern"] for h in d.get("ssh_hosts", [])),
}
for k, v in vals.items():
    v = render(v) if isinstance(v, str) else v
    print(f"{k}={shlex.quote(str(v))}")
PY
)" || { echo "無法解析 $VARS_FILE(需 python3 + PyYAML)"; exit 2; }

# ============================================================ 靜態
if [ "$STATIC" -eq 1 ]; then
  header "靜態驗證"
  if have ansible-playbook; then
    if (cd "$REPO" && ansible-playbook --syntax-check playbook.yml >/dev/null 2>&1); then
      pass "ansible-playbook --syntax-check"
    else
      fail "ansible-playbook --syntax-check"
    fi
  else
    warn "ansible-playbook 不存在,略過"
  fi

  python3 - "$REPO" <<'PY'
import glob, sys, yaml
ok = True
for f in glob.glob(sys.argv[1] + "/**/*.yml", recursive=True):
    try:
        yaml.safe_load(open(f))
    except Exception as e:
        ok = False; print("      YAML FAIL:", f, e)
sys.exit(0 if ok else 1)
PY
  if [ $? -eq 0 ]; then pass "全部 YAML 可解析"; else fail "YAML 解析失敗(見上方)"; fi

  rc=0
  python3 - "$REPO" <<'PY' || rc=$?
import glob, sys
try:
    from jinja2 import Environment
except ImportError:
    sys.exit(77)
env = Environment()
ok = True
for f in glob.glob(sys.argv[1] + "/templates/*.j2"):
    try:
        env.parse(open(f).read())
    except Exception as e:
        ok = False; print("      JINJA FAIL:", f, e)
sys.exit(0 if ok else 1)
PY
  if [ "$rc" -eq 0 ]; then pass "全部模板 Jinja2 語法合法"
  elif [ "$rc" -eq 77 ]; then warn "jinja2 模組不存在,略過模板檢查"
  else fail "Jinja2 模板語法錯誤(見上方)"; fi
fi

# ============================================================ apt
header "apt|套件 / 金鑰 / 服務"
for p in vivaldi signal-desktop tailscale syncthing keepassxc keyd fcitx5-mcbopomofo openjdk-"$JAVA_MAJOR"-jdk; do
  if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q 'ok installed'; then
    pass "已安裝:$p"
  else
    fail "未安裝:$p"
  fi
done

if have nvim; then
  if nvim --version 2>/dev/null | head -1 | grep -q "$NVIM_VERSION"; then
    pass "nvim = $NVIM_VERSION"
  else
    fail "nvim 版本不符" "期望 $NVIM_VERSION,實際 $(nvim --version 2>/dev/null | head -1)"
  fi
else
  fail "nvim 不存在"
fi
if [ "$NVIM_METHOD" = "tarball" ]; then
  if [ "$(readlink -f /usr/local/bin/nvim 2>/dev/null)" = "/opt/nvim-linux-x86_64/bin/nvim" ]; then
    pass "nvim symlink:/usr/local/bin → /opt"
  else
    fail "nvim symlink 不符(tarball 模式應指向 /opt/nvim-linux-x86_64/bin/nvim)"
  fi
fi

if have java; then
  if java -version 2>&1 | grep -q "version \"$JAVA_MAJOR\."; then
    pass "Java = $JAVA_MAJOR(LTS)"
  else
    fail "Java 版本不符" "$(java -version 2>&1 | head -1)"
  fi
else
  fail "java 不存在"
fi
if grep -q '^export JAVA_HOME=' /etc/profile.d/99-java.sh 2>/dev/null; then
  pass "JAVA_HOME(/etc/profile.d/99-java.sh)"
else
  fail "/etc/profile.d/99-java.sh 缺 JAVA_HOME"
fi

miss=0
for r in $REPO_NAMES; do
  if [ -f "/etc/apt/keyrings/$r.asc" ] || [ -f "/etc/apt/keyrings/$r.gpg" ]; then :; else
    miss=$((miss + 1)); printf '      缺金鑰:%s\n' "$r"
  fi
done
if [ "$miss" -eq 0 ]; then pass "APT 金鑰 ${REPO_COUNT}/${REPO_COUNT} 齊備(/etc/apt/keyrings)"; else fail "APT 金鑰缺 $miss 把"; fi

miss=0
for r in $REPO_NAMES; do
  [ -f "/etc/apt/sources.list.d/$r.sources" ] || { miss=$((miss + 1)); printf '      缺 .sources:%s\n' "$r"; }
done
if [ "$miss" -eq 0 ]; then pass "deb822 sources ${REPO_COUNT}/${REPO_COUNT} 齊備"; else fail "deb822 sources 缺 $miss 個"; fi

# 快取可見性守衛:deb822 只保證檔案存在,不保證 repo 可抓;
# apt 對缺失元件僅 N: 提示即靜默跳過 —— 以下兩項把該失敗類別變成可偵測。
if apt-cache policy docker-ce 2>/dev/null | grep -q 'download.docker.com'; then
  pass "docker repo 已反映於 apt 快取(docker-ce 可見)"
else
  fail "docker-ce 不在 apt 快取" "常見因:元件寫錯(Docker 應為 stable);sudo apt update 觀察 N:/E: 訊息"
fi
if [ "${NODE_METHOD:-}" = "nodesource" ]; then
  if apt-cache policy nodejs 2>/dev/null | grep -q 'deb.nodesource.com'; then
    pass "nodejs 候選來自 NodeSource"
  else
    fail "nodejs 候選非 NodeSource" "nodesource repo 未反映於快取;sudo apt update 觀察輸出"
  fi
fi

systemctl is-active --quiet tailscaled 2>/dev/null && pass "tailscaled 運行中" || fail "tailscaled 未運行"
if systemctl --user is-active --quiet syncthing.service 2>/dev/null; then
  pass "syncthing(使用者層服務)運行中"
else
  warn "syncthing 使用者服務未確認" "需於圖形 session 內執行(XDG/DBus)"
fi

# ============================================================ ime
header "ime|Fcitx5 + 小麥注音 + KWin"
if have kreadconfig6; then
  cur="$(kreadconfig6 --file kwinrc --group Wayland --key InputMethod)"
  if [ "$cur" = "$KWIN_IM" ]; then pass "kwinrc InputMethod = fcitx5-wayland-launcher"
  else fail "kwinrc InputMethod 不符" "期望 $KWIN_IM,實際 ${cur:-<空>}"; fi
  cur="$(kreadconfig6 --file kwinrc --group Wayland --key VirtualKeyboardEnabled)"
  if [ "$cur" = "true" ]; then pass "VirtualKeyboardEnabled = true"
  else fail "VirtualKeyboardEnabled ≠ true(實際 ${cur:-<空>})"; fi
else
  warn "kreadconfig6 不存在(KDE 未安裝?),略過 kwinrc 檢查"
fi

if grep -q 'run_im none' "$HOME/.xinputrc" 2>/dev/null; then
  pass "im-config 已停用(run_im none)"
else
  warn "~/.xinputrc 非 none" "ime 模組未跑,或曾被手動更改"
fi

if grep -q '^XMODIFIERS=@im=fcitx$' /etc/environment 2>/dev/null; then
  pass "/etc/environment:XMODIFIERS=@im=fcitx"
else
  fail "/etc/environment 缺 XMODIFIERS=@im=fcitx"
fi

for kv in "GTK:$IME_GTK" "QT:$IME_QT"; do
  mod="${kv%%:*}"; want="${kv##*:}"
  if grep -qE "^${mod}_IM_MODULE=" /etc/environment 2>/dev/null; then st="set"; else st="unset"; fi
  if [ "$st" = "$want" ]; then pass "${mod}_IM_MODULE = $want(符合設計)"
  else fail "${mod}_IM_MODULE 應為 $want,實為 $st"; fi
done

if [ -f "$HOME/.config/fcitx5/profile" ] && grep -q mcbopomofo "$HOME/.config/fcitx5/profile"; then
  pass "fcitx5 profile 含小麥注音"
else
  warn "fcitx5 profile 未見 mcbopomofo" "可能尚未登入圖形 session,或 ime 模組未跑"
fi

if journalctl --user -b --no-pager 2>/dev/null | grep -q 'native input method protocol'; then
  pass "KWin 原生輸入法通道已建立(journal)"
else
  warn "未見 native input method journal 記錄" "需登出登入後於圖形 session 驗證"
fi

# ============================================================ dev
header "dev|LazyVim 與腳本"
[ -f "$HOME/.config/nvim/init.lua" ] && pass "~/.config/nvim/init.lua 存在" || fail "nvim 設定未部署"
[ -f "$HOME/.config/nvim/.ansible-deployed" ] && pass "ansible 部署標記存在" || warn "無部署標記(設定可能為手動放置)"
have wl-copy && pass "wl-clipboard 已安裝" || fail "wl-clipboard 缺"
have rsync  && pass "rsync 已安裝" || fail "rsync 缺"

# ============================================================ appimage
header "appimage|LocalSend / Beeper"
[ -x "$HOME/Applications/$LOCALSEND_FILE" ] && pass "LocalSend AppImage 可執行" || fail "~/Applications/$LOCALSEND_FILE 不存在或不可執行"
[ -x "$HOME/Applications/$BEEPER_FILE" ]    && pass "Beeper AppImage 可執行"    || fail "~/Applications/$BEEPER_FILE 不存在或不可執行"
for d in localsend beeper; do
  [ -f "$HOME/.local/share/applications/$d.desktop" ] && pass ".desktop:$d" || fail ".desktop 缺:$d"
done

# ============================================================ desktop
header "desktop|SDDM / Dolphin / keyd"
if have kreadconfig6; then
  cur="$(kreadconfig6 --file kdeglobals --group General --key TerminalApplication)"
  if [ "$cur" = "$TERMINAL_APP" ]; then pass "預設終端機 TerminalApplication = $TERMINAL_APP"
  else fail "TerminalApplication ≠ $TERMINAL_APP(實際 ${cur:-<空>})"; fi
  cur="$(kreadconfig6 --file kdeglobals --group General --key TerminalService)"
  if [ "$cur" = "$TERMINAL_SVC" ]; then pass "TerminalService = $TERMINAL_SVC"
  else fail "TerminalService ≠ $TERMINAL_SVC(實際 ${cur:-<空>})"; fi
  cur="$(kreadconfig6 --file kwinrc --group Desktops --key Number)"
  if [ "$cur" = "$KDE_VDESKTOPS" ]; then pass "虛擬桌面數 = $KDE_VDESKTOPS"
  else fail "虛擬桌面數不符" "期望 $KDE_VDESKTOPS,實際 ${cur:-<空>}"; fi
  cur="$(kreadconfig6 --file kwinrc --group Desktops --key Rows)"
  if [ "$cur" = "$KDE_VROWS" ]; then pass "虛擬桌面列數 = $KDE_VROWS"
  else fail "虛擬桌面列數不符" "期望 $KDE_VROWS,實際 ${cur:-<空>}"; fi
fi
[ -f /etc/sddm.conf.d/50-ansible.conf ] && pass "SDDM drop-in 已部署" || fail "/etc/sddm.conf.d/50-ansible.conf 缺"

out="$(dbus-send --session --print-reply=literal --dest=org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "string:var ps=panels(); var want='${KDE_PANEL_HIDING}'; var bad=0; for(var i=0;i<ps.length;i++){ if(ps[i].hiding!==want){bad++;} } print(bad);" 2>/dev/null)"
if [ $? -ne 0 ]; then
  warn "面板隱藏無法經 DBus 查詢" "需於圖形 session 執行(plasmashell DBus)"
elif [ "$(printf '%s' "$out" | tr -d '[:space:]')" = "0" ]; then
  pass "面板隱藏 = ${KDE_PANEL_HIDING}(全部面板)"
else
  fail "面板隱藏不符" "期望 ${KDE_PANEL_HIDING};相差 $(printf '%s' "$out" | tr -d '[:space:]') 個面板"
fi

# ============================================================ extra
header "extra|工具鏈 / 群組 / Docker / 字型"
for g in $GROUPS_WANT; do
  if getent group "$g" 2>/dev/null | grep -qw "$USER"; then
    if id -nG | tr ' ' '\n' | grep -qx "$g"; then
      pass "群組 $g:已設定且生效"
    else
      warn "群組 $g:已設定,本 session 未生效" "登出登入後生效"
    fi
  else
    fail "群組 $g:未設定(extra 模組未跑?)"
  fi
done

systemctl is-active --quiet docker 2>/dev/null && pass "docker 服務運行中" || fail "docker 服務未運行"
if id -nG | grep -qw docker; then
  if docker compose version >/dev/null 2>&1; then pass "docker compose plugin"; else fail "docker compose plugin 異常"; fi
else
  warn "docker CLI 檢查略過(docker 群組本 session 未生效)"
fi

if have node; then
  node --version 2>/dev/null | grep -q "v$NODE_MAJOR\." && pass "Node = v$NODE_MAJOR.x" \
    || fail "Node 版本不符" "期望 v$NODE_MAJOR.x,實際 $(node --version 2>/dev/null)"
else
  fail "node 不存在"
fi
if have pnpm; then
  pnpm --version 2>/dev/null | grep -q "^$PNPM_VERSION" && pass "pnpm = $PNPM_VERSION" \
    || fail "pnpm 版本不符" "期望 $PNPM_VERSION,實際 $(pnpm --version 2>/dev/null)"
else
  fail "pnpm 不存在"
fi
if have uv; then
  uv --version 2>/dev/null | grep -q "$UV_VERSION" && pass "uv = $UV_VERSION" \
    || fail "uv 版本不符" "期望 $UV_VERSION,實際 $(uv --version 2>/dev/null)"
else
  fail "uv 不存在"
fi
if have fc-list; then
  fc-list 2>/dev/null | grep -qi 'JetBrainsMono.*Nerd' && pass "Nerd Font 已安裝(fc-list)" || fail "fc-list 未見 JetBrainsMono Nerd"
else
  warn "fc-list 不存在,略過字型檢查"
fi

grep -q 'ANSIBLE: local bin PATH' "$HOME/.bashrc" 2>/dev/null && pass "~/.bashrc PATH 標記區塊" || fail "~/.bashrc 缺 PATH 標記區塊"
[ "$(git config --global core.editor 2>/dev/null)" = "nvim" ] && pass "git core.editor = nvim" || fail "git core.editor ≠ nvim"
[ -n "$(git config --global user.email 2>/dev/null)" ] && pass "git user.email 已設" || fail "git user.email 未設"

# ============================================================ opencode
header "opencode|安裝與移植"
if have opencode; then
  opencode --version 2>/dev/null | grep -q "$OPENCODE_VERSION" && pass "opencode = $OPENCODE_VERSION" \
    || fail "opencode 版本不符" "期望 $OPENCODE_VERSION,實際 $(opencode --version 2>/dev/null)"
else
  fail "opencode 不存在"
fi
OC_HOME="$HOME/.config/opencode"
for f in AGENTS.md skills/hi/SKILL.md skills/bye/SKILL.md skills/commits/SKILL.md commands/btw.md agents/btw.md cli.json opencode.json; do
  [ -f "$OC_HOME/$f" ] && pass "已移植:$f" || fail "缺:$f"
done
if [ -d "$OC_HOME/node_modules/@opencode-ai/plugin" ]; then
  pass "plugin 依賴已建(node_modules)"
else
  warn "node_modules 未建" "opencode 模組的 npm ci 未跑,或刻意跳過"
fi

# ============================================================ secrets
header "secrets|SSH 框架"
if [ -d "$HOME/.ssh" ]; then
  [ "$(stat -c %a "$HOME/.ssh" 2>/dev/null)" = "700" ] && pass "~/.ssh = 0700" || fail "~/.ssh 權限 $(stat -c %a "$HOME/.ssh" 2>/dev/null) ≠ 0700"
else
  fail "~/.ssh 不存在"
fi
if [ -f "$HOME/.ssh/config" ]; then
  pass "~/.ssh/config 存在"
  [ "$(stat -c %a "$HOME/.ssh/config" 2>/dev/null)" = "600" ] && pass "config = 0600" || fail "config 權限 ≠ 0600"
else
  fail "~/.ssh/config 缺"
fi
for p in $SSH_PATTERNS; do
  grep -qE "^Host ${p}$" "$HOME/.ssh/config" 2>/dev/null && pass "ssh config 主機:$p" || fail "ssh config 缺 Host $p"
done

nkeys=0; bad=""
while IFS= read -r f; do
  nkeys=$((nkeys + 1))
  [ "$(stat -c %a "$f" 2>/dev/null)" = "600" ] || bad="$bad $f"
done < <(find "$HOME/.ssh" -maxdepth 1 -type f ! -name '*.pub' ! -name known_hosts ! -name config 2>/dev/null)
if [ "$nkeys" -eq 0 ]; then
  warn "~/.ssh 尚無私鑰" "manual 模式屬預期:經 Syncthing/USB 放回後重跑 --tags secrets"
elif [ -n "$bad" ]; then
  fail "私鑰權限 ≠ 0600:$bad"
else
  pass "私鑰 $nkeys 把,權限皆 0600"
fi

# ============================================================ 摘要
header "摘要"
printf ' PASS=%d  FAIL=%d  WARN=%d\n\n' "$PASS" "$FAIL" "$WARN"
if [ "$FAIL" -eq 0 ]; then
  printf '%s✔ 全部必要檢查通過%s(WARN 為登出登入/手動項,見各註記)\n' "$C_G" "$C_0"
  exit 0
else
  printf '%s✘ %d 項失敗——對照上方訊息修正後重跑。\n' "$C_R" "$FAIL"
  exit 1
fi
