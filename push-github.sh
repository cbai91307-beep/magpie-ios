#!/usr/bin/env bash
# 一键把 magpie-ios 推上 GitHub 并触发 CI。
# 没有授权时会弹 GitHub 登录窗口(点一次授权即可,之后凭据存在 Windows 凭据管理器)。
# 用法: bash push-github.sh [仓库名,默认 magpie-ios]
set -euo pipefail
cd "$(dirname "$0")"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GCM_INTERACTIVE=gui   # 允许弹浏览器/授权窗

REPO_NAME="${1:-magpie-ios}"

# 1. 拿凭据:没有授权就弹 GitHub 登录(GCM 直接调用,绕过 C 盘 gitconfig 权限问题)
CRED=$(printf "protocol=https\nhost=github.com\n\n" | GCM_INTERACTIVE=always git-credential-manager get 2>/dev/null | grep -E "^(username|password)=" || true)
if [ -z "$CRED" ]; then
  echo "没有拿到 GitHub 授权(窗口被关掉或超时)"
  exit 1
fi
TOKEN=$(sed -n 's/^password=//p' <<<"$CRED")
LOGIN=$(curl -fsS -H "Authorization: Bearer $TOKEN" https://api.github.com/user \
  | sed -n 's/.*"login": *"\([^"]*\)".*/\1/p' | head -1)
if [ -z "$LOGIN" ]; then
  echo "token 无效或 api.github.com 连不上,重跑一次试试"
  exit 1
fi
echo "GitHub 账号: $LOGIN"

# 2. 建公开仓库(CI 免费 macOS runner 要求公开;已存在则跳过)
CODE=$(curl -sS -o /tmp/ghrepo.json -w "%{http_code}" -X POST \
  -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.github+json" \
  https://api.github.com/user/repos \
  -d "{\"name\":\"$REPO_NAME\",\"private\":false,\"description\":\"magpie iOS port: nogui core via gomobile + SwiftUI shell\"}")
if [ "$CODE" != "201" ] && ! grep -q "already exists" /tmp/ghrepo.json; then
  echo "建仓库失败(HTTP $CODE):"
  cat /tmp/ghrepo.json
  exit 1
fi

# 3. 推送(push 到 main 自动触发 Actions build-ios)
git remote remove origin 2>/dev/null || true
git remote add origin "https://github.com/$LOGIN/$REPO_NAME.git"
git -c credential.helper=manager push -u origin main
echo
echo "推送完成。CI 在这里跑(出未签名 ipa):"
echo "https://github.com/$LOGIN/$REPO_NAME/actions"
