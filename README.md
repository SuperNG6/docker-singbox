# sing-box Docker Image

[![GitHub Actions Workflow Status](https://img.shields.io/github/actions/workflow/status/SuperNG6/docker-singbox/Auto%20Build%20Image.yml?branch=main\&logo=github\&label=Auto%20Build)](https://github.com/SuperNG6/docker-singbox/actions/workflows/Auto%20Build%20Image.yml)
[![Docker Pulls](https://img.shields.io/docker/pulls/superng6/singbox?logo=docker\&label=Docker%20Hub%20Pulls)](https://hub.docker.com/r/superng6/singbox)
[![GitHub Stars](https://img.shields.io/github/stars/SuperNG6/docker-singbox?logo=github\&label=Stars)](https://github.com/SuperNG6/docker-singbox)

一个基于 [SagerNet/sing-box](https://github.com/SagerNet/sing-box) 官方源码自动构建的多平台 Docker 镜像。

官方文档: [https://sing-box.sagernet.org](https://sing-box.sagernet.org/)

---

## 镜像仓库地址

镜像同时推送到 Docker Hub 和 GitHub Container Registry (GHCR)。

* **Docker Hub:**

  ```console
  docker pull superng6/singbox
  ```
* **GHCR.io:**

  ```console
  docker pull ghcr.io/superng6/singbox
  ```

---

## 标签 (Tags) 与功能

本仓库根据上游官方 Release 自动构建并维护两个主要标签：

* **`latest`** & `version tag` (如 `v1.10.0`)
  稳定版 [SagerNet/sing-box 的最新稳定版 (Stable Release)](https://github.com/SagerNet/sing-box/releases)，推荐生产环境使用。

* **`dev`** & `version tag` (如 `v1.12.0-rc.1`)
  开发版 (Pre-release)，包含最新功能，适合测试和尝鲜。

### 编译参数

构建时从所选 sing-box 版本的源码中读取官方 Docker 构建参数。稳定版和开发版各自使用对应版本的文件。

* `release/DEFAULT_BUILD_TAGS_OTHERS` 决定编译时启用的功能。
* `release/LDFLAGS` 提供上游的链接参数，构建时另行写入版本号并去除调试信息。

运行 `docker run --rm superng6/singbox:latest version` 查看实际版本和编译标签。查看开发版时将 `latest` 换成 `dev`。

手动构建历史版本时，如果上述任一文件缺失或为空，构建会停止。

---

## 支持的架构

通过 GitHub Actions 自动构建，支持以下架构：

* `linux/amd64` (v1/v2/v3 自动优化选择)
* `linux/arm64` (arm64/v8)
* `linux/arm/v7`
* `linux/ppc64le`
* `linux/s390x`

> **Note:**
> 多架构支持，为 `amd64` 平台同时提供了 `v1` (通用), `v2`, `v3` 三种优化构建。
> 当执行 `docker pull` 或运行容器时，Docker 客户端会自动根据你的宿主机 CPU 支持的指令集级别，拉取并运行性能最优的那个镜像变体，无需任何手动配置。
>
> **性能优势：**
> * **x86-64-v2**: 相比 v1，增加了 SSE3, SSE4, POPCNT 等指令集支持。适用于大多数现代 CPU（大约 2009 年以后）。
> * **x86-64-v3**: 相比 v2，进一步增加了 AVX, AVX2, BMI1, BMI2, F16C, FMA, LZCNT, MOVBE, OSXSAVE 等指令集支持。适用于较新的 CPU（大约 2015 年以后，如 Haswell 及更新架构）。

---

## Dockerfile 设计说明

* 使用多阶段构建，第一阶段基于 `golang:1.27` 交叉编译。
* 运行阶段基于 `gcr.io/distroless/static-debian12:latest`，安全无 Shell。

---

## 配置文件和数据卷

* `/etc/sing-box/config.json` 配置文件位置。
* 你可以将 GeoIP、GeoSite 等数据文件放入 `/etc/sing-box/`，并在配置中引用。
* 挂载覆盖 `/etc/sing-box` 目录，实现灵活配置管理。

---

## 使用示例

以下示例展示如何在支持 TUN 设备的模式下运行 sing-box。

### Docker Compose (推荐)

**Docker Hub 镜像示例：**

```yaml
services:
  sing-box:
    image: superng6/singbox:latest
    container_name: sing-box
    restart: unless-stopped
    network_mode: host
    volumes:
      - ./config.json:/etc/sing-box/config.json
    cap_add:
      - NET_ADMIN
    devices:
      - /dev/net/tun
```

**GHCR 镜像示例：**

```yaml
services:
  sing-box:
    image: ghcr.io/superng6/singbox:latest
    container_name: sing-box
    restart: unless-stopped
    network_mode: host
    volumes:
      - ./config.json:/etc/sing-box/config.json
    cap_add:
      - NET_ADMIN
    devices:
      - /dev/net/tun
```

### Docker CLI

**Docker Hub：**

```bash
docker run -d \
  --name sing-box \
  --network host \
  --restart unless-stopped \
  -v ./config.json:/etc/sing-box/config.json \
  --cap-add NET_ADMIN \
  --device /dev/net/tun \
  superng6/singbox:latest
```

**GHCR：**

```bash
docker run -d \
  --name sing-box \
  --network host \
  --restart unless-stopped \
  -v ./config.json:/etc/sing-box/config.json \
  --cap-add NET_ADMIN \
  --device /dev/net/tun \
  ghcr.io/superng6/singbox:latest
```


---

## 自动化构建

自动工作流每天 UTC 21:30 检查上游最新稳定版和预发布版。只有在所有平台构建成功、镜像清单推送到 Docker Hub 和 GHCR 并通过检查后，才会更新对应的 `ReleaseTag` 或 `PreReleaseTag`。

两个版本独立记录。若其中一个发布失败，下次定时检查会重试该通道的上游最新版。也可以手动触发 **Auto Build Docker Image** 提前重试。

构建状态查看：[GitHub Actions](https://github.com/SuperNG6/docker-singbox/actions)

---

## License

```
Copyright (C) 2023 by nekohasekai <contact-sagernet@sekai.icu>

This program is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

This program is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with this program. If not, see <http://www.gnu.org/licenses/>.
```

---

