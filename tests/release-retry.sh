#!/bin/bash
# 离线回归测试，使用模拟的 GitHub API 和临时 Git 远端。
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GITHUB_REF=refs/heads/main GITHUB_OUTPUT="$tmp/output"
export STABLE_VERSION="" PRE_VERSION=""

git init -q --bare -b main "$tmp/origin"
git init -q -b main "$tmp/repo"
cd "$tmp/repo"
git remote add origin "$tmp/origin"
echo v1.0.0 > ReleaseTag
echo v1.1.0-beta.1 > PreReleaseTag
git add ReleaseTag PreReleaseTag
git -c user.name=test -c user.email=test@example.com commit -qm initial
git push -q origin HEAD:main

curl() {
  case "${!#}" in
    */latest) echo '{"tag_name":"v1.0.1"}' ;;
    *per_page=100) echo '[{"prerelease":true,"tag_name":"v1.1.0-beta.2"}]' ;;
    *) return 1 ;;
  esac
}
export -f curl

check_builds() {
  : > "$GITHUB_OUTPUT"
  bash "$root/.github/workflows/update_release_tag.sh"
  grep -Fxq "should_build_stable=$1" "$GITHUB_OUTPUT"
  grep -Fxq "should_build_pre=$2" "$GITHUB_OUTPUT"
  grep -Fxq 'stable_version=v1.0.1' "$GITHUB_OUTPUT"
  grep -Fxq 'pre_version=v1.1.0-beta.2' "$GITHUB_OUTPUT"
  test -z "$(git status --porcelain)"
}

record() {
  STABLE_VERSION="$1" PRE_VERSION="$2" bash "$root/.github/scripts/record_published_tags.sh"
}

# 构建失败时不写回，下次检测仍需构建两个版本。
initial=$(git rev-parse HEAD)
check_builds true true
check_builds true true
test "$(git rev-parse HEAD)" = "$initial"

# 仅稳定版成功，下一次只重试预发布版。
record v1.0.1 ""
test "$(git --git-dir="$tmp/origin" show main:ReleaseTag)" = v1.0.1
test "$(git --git-dir="$tmp/origin" show main:PreReleaseTag)" = v1.1.0-beta.1
check_builds false true
record "" v1.1.0-beta.2
check_builds false false

# 重复写回无需提交。
published=$(git rev-parse HEAD)
record v1.0.1 v1.1.0-beta.2
test "$(git rev-parse HEAD)" = "$published"

# 远端拒绝推送时，重试三次后必须报错，远端标签保持不变。
cat > "$tmp/origin/hooks/pre-receive" <<'HOOK'
#!/bin/bash
echo rejected >> attempts
exit 1
HOOK
chmod +x "$tmp/origin/hooks/pre-receive"
if record v1.0.2 v1.1.0-beta.3 2>"$tmp/rejections"; then
  exit 1
fi
test "$(wc -l < "$tmp/origin/attempts")" -eq 3
test "$(git --git-dir="$tmp/origin" rev-parse main)" = "$published"
echo "发布重试测试通过"
