#!/bin/bash
set -euo pipefail

# 未成功发布的通道传入空值，保留它上次成功发布的版本。
changes=()
if [[ -n ${STABLE_VERSION:-} ]]; then
  printf '%s\n' "$STABLE_VERSION" > ReleaseTag
  git add -- ReleaseTag
  changes+=("Update stable to $STABLE_VERSION.")
fi
if [[ -n ${PRE_VERSION:-} ]]; then
  printf '%s\n' "$PRE_VERSION" > PreReleaseTag
  git add -- PreReleaseTag
  changes+=("Update pre-release to $PRE_VERSION.")
fi

if git diff --cached --quiet; then
  echo "没有需要写回的版本。"
  exit 0
fi

git config --local user.email "action@github.com"
git config --local user.name "GitHub Action"
git commit -m "${changes[*]}"

# 从本次构建的提交开始变基，避免覆盖构建期间其他人提交的版本。
for attempt in {1..3}; do
  if git fetch origin "$GITHUB_REF"; then
    git rebase FETCH_HEAD
    if git push origin "HEAD:$GITHUB_REF"; then
      exit 0
    fi
  fi
  echo "版本写回失败 ($attempt/3)" >&2
  if (( attempt < 3 )); then sleep 2; fi
done
exit 1
