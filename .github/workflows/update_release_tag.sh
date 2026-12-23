#!/bin/bash

# 保证脚本在出错时立即退出
set -e

# 通过 GitHub API 获取版本号
# 使用 /releases/latest 获取最新稳定版，避免分页问题（默认只返回30条，若有超过30个预发布版在稳定版之后则会漏掉稳定版）
# 使用 per_page=100 获取预发布版，减少遗漏风险
# 若 GITHUB_TOKEN 存在则添加认证头以避免 API 速率限制
CURL_AUTH_ARGS=()
if [ -n "${GITHUB_TOKEN}" ]; then
  CURL_AUTH_ARGS=(-H "Authorization: token ${GITHUB_TOKEN}")
fi

fetch_json() {
  local url="$1"
  local response=""
  local attempt

  # 每次请求独立捕获响应，避免重试时将截断响应与新响应拼接。
  # stdout 只用于返回 JSON；诊断信息必须写入 stderr。
  for attempt in {1..4}; do
    if response=$(curl --http1.1 -sS --fail \
      --connect-timeout 15 \
      --max-time 60 \
      -H "Accept: application/vnd.github.v3+json" \
      "${CURL_AUTH_ARGS[@]}" \
      "${url}"); then
      if printf '%s' "${response}" | jq -e -s \
        'length == 1 and (.[0] | type == "object" or type == "array")' >/dev/null 2>&1; then
        printf '%s' "${response}"
        return 0
      fi
      echo "警告: GitHub API 返回了空响应或无效 JSON ($attempt/4)。" >&2
    else
      echo "警告: GitHub API 请求失败 ($attempt/4)。" >&2
    fi

    if [ "$attempt" -lt 4 ]; then
      sleep 2
    fi
  done

  echo "警告: GitHub API 重试耗尽，跳过该版本的本次更新: ${url}" >&2
  return 0
}

LATEST_RELEASE_JSON=$(fetch_json "https://api.github.com/repos/SagerNet/sing-box/releases/latest")
ALL_RELEASES_JSON=$(fetch_json "https://api.github.com/repos/SagerNet/sing-box/releases?per_page=100")

RELEASE_TAG=$(printf '%s' "${LATEST_RELEASE_JSON}" | jq -r 'select(type == "object" and .draft == false and .prerelease == false) | .tag_name // empty')
PRERELEASE_TAG=$(printf '%s' "${ALL_RELEASES_JSON}" | jq -r 'if type == "array" then ([.[] | select(.prerelease == true and .draft == false)] | first | .tag_name // empty) else empty end')

# ReleaseTag/PreReleaseTag record successfully published versions only.
# This prepare step does not write or push any files.
SHOULD_BUILD_STABLE=false
SHOULD_BUILD_PRE=false
LocalReleaseTag=$(head -n1 ReleaseTag)
LocalPrereleaseTag=$(head -n1 PreReleaseTag)

validate_tag() {
    [[ -z "$1" || "$1" =~ ^v[0-9][a-zA-Z0-9._-]*$ ]] || {
        echo "Invalid sing-box version: $1" >&2
        return 1
    }
}
validate_tag "$RELEASE_TAG"
validate_tag "$PRERELEASE_TAG"
if [[ -n "$RELEASE_TAG" && "$LocalReleaseTag" != "$RELEASE_TAG" ]]; then
    SHOULD_BUILD_STABLE=true
fi
if [[ -n "$PRERELEASE_TAG" && "$LocalPrereleaseTag" != "$PRERELEASE_TAG" ]]; then
    SHOULD_BUILD_PRE=true
fi
printf 'Stable: %s -> %s; build=%s\n' "$LocalReleaseTag" "$RELEASE_TAG" "$SHOULD_BUILD_STABLE"
printf 'Pre-release: %s -> %s; build=%s\n' "$LocalPrereleaseTag" "$PRERELEASE_TAG" "$SHOULD_BUILD_PRE"

# 设置 GitHub Output
echo "stable_version=${RELEASE_TAG}" >> "$GITHUB_OUTPUT"
echo "pre_version=${PRERELEASE_TAG}" >> "$GITHUB_OUTPUT"
echo "should_build_stable=${SHOULD_BUILD_STABLE}" >> "$GITHUB_OUTPUT"
echo "should_build_pre=${SHOULD_BUILD_PRE}" >> "$GITHUB_OUTPUT"
