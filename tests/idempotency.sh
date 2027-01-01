#!/usr/bin/env bash
# =============================================================================
# tests/idempotency.sh — 冪等性斷言:連跑兩次 playbook,第二次 changed 必須為 0。
# 這是本專案的核心品質指標:任何非零 changed 都是冪等性破口。
#
# 用法:
#   ./tests/idempotency.sh                    # 全跑兩次
#   ./tests/idempotency.sh --tags apt         # 僅 apt 模組兩次
#
# 需互動輸入 sudo 密碼(-K,兩次)。已知合法例外:距前次逾一小時,
# apt 快取任務(cache_valid_time 3600)會合法地 changed=1。
# =============================================================================
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

EXTRA=()
while [ $# -gt 0 ]; do
  case "$1" in
    --tags) shift; EXTRA+=(--tags "$1") ;;
    -h|--help) sed -n '3,13p' "$0"; exit 0 ;;
    *) echo "未知參數:$1"; exit 2 ;;
  esac
  shift
done

have() { command -v "$1" >/dev/null 2>&1; }
have ansible-playbook || { echo "需要 ansible-playbook(sudo apt install ansible)"; exit 2; }

CHANGED=-1
run_play() {
  local log="/tmp/ansible-idem-$$.log"
  if ! (cd "$REPO" && ansible-playbook playbook.yml -K "${EXTRA[@]}" 2>&1 | tee "$log"); then
    echo "執行失敗(尾 30 行如下)"; tail -30 "$log"; rm -f "$log"; return 2
  fi
  CHANGED="$(grep -oE 'changed=[0-9]+' "$log" | tail -1 | cut -d= -f2)"
  rm -f "$log"
}

echo "== 第一次執行(建立/補齊狀態)=="
run_play || exit 2
c1="$CHANGED"

echo
echo "== 第二次執行(冪等斷言)=="
run_play || exit 2
c2="$CHANGED"

echo
echo "第一次 changed=$c1 / 第二次 changed=$c2"
if [ "$c2" -eq 0 ]; then
  echo "冪等性:通過(第二次零變更)"
  exit 0
else
  echo "冪等性:未通過——第二次仍有 $c2 項變更。"
  echo "已知合法例外:逾一小時後的 apt 快取更新(changed=1)。"
  echo "定位方式:cd $REPO && ansible-playbook playbook.yml -K --diff(觀察何者變更)"
  exit 1
fi
