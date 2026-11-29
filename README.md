<h1 align="center">bili_novel_packer-S</h1>

<p align="center">
    <img alt="License" src="https://img.shields.io/badge/license-MIT-blue">
    <img alt="Language" src="https://img.shields.io/badge/language-Dart-brightness">
    <img alt="Dart SDK" src="https://img.shields.io/badge/Dart-%3E%3D3.11-0175C2">
</p>

<p align="center">
    轻小说打包器（接手维护版）
</p>

<hr/>

## 介绍

`bili_novel_packer-S` 用于从支持的轻小说网站抓取小说，并打包为结构完整的 EPUB 电子书，包含封面、插图、目录，支持分卷与多卷合并。

本项目基于 [Montaro2017/bili_novel_packer](https://github.com/Montaro2017/bili_novel_packer) 改造。原项目已停止维护，站点反爬策略更新后原版无法继续使用，因此由本仓库接手维护：在保留原有交互方式与输出结构的前提下，修复站点适配问题，并补充了稳定性、断点续传与内容质量方面的能力。

### 支持的网站

| 站点 | 域名 |
| --- | --- |
| 哔哩轻小说 | `bilinovel.net` / `bilinovel.com` / `linovelib.com` |
| 轻小说文库 | `wenku8.net` |

## 相对原版的改进

### 站点适配

- 适配哔哩轻小说 2026-11 新版 `chapterlog.js` 混淆方案（字符串数组混淆），段落乱序还原继续有效
- 兼容新旧三代混淆格式，站点再次变更时错误信息会明确指出解析失败而非静默输出错序内容
- 重定向域名动态跟踪，并限制重定向次数

### 稳定性

- **请求超时**：连接/发送 30 秒，接收阶段 3 分钟无任何数据即判定连接挂死
- **超时重试**：默认无限重试直到恢复正常，指数退避（3s→6s→12s→24s→30s 封顶）
- **错误分类**：只重试可自愈错误（超时、连接中断、5xx、429）；404/403 等确定性错误立即失败，避免对死链空转
- **重试可见**：每次重试在控制台输出原因与次数，便于判断程序是否仍在工作

### 断点续传

- 三级缓存：章节 HTML、图片字节、成品 EPUB
- 缓存目录 `cache/<站点域名>-<小说ID>/`，按书隔离，重跑自动命中，不再重复请求
- 成品 EPUB 采用「临时文件写完再重命名」，保证「文件存在 = 完整成品」
- 重跑时已存在的 EPUB 自动跳过，避免误覆盖

### 性能

- 章节与图片并发预取（默认 4 章一批），消除「等待—处理」的空闲间隙
- 并发不突破站点限速：文本 30 次/分钟、图片 20 次/分钟
- 写入严格按原顺序进行，章节编号、目录、图片编号与原行为完全一致

### 内容质量

- 图片按真实格式（JPEG/PNG/GIF/BMP/WebP）识别并写入正确的扩展名与媒体类型
- 损坏或无法识别的图片不写入 EPUB，避免成品中出现坏图
- 缺图与失败章节汇总：控制台提示 + 书目录下生成 `pack-report.json`
- 章节下载失败策略可选：默认严格（中断整个打包）或跳过失败章节继续
- 保留 ruby 注音样式，自动清理空段落
- 章节标题统一转义处理，防止站点内容注入

## 下载

前往 [Releases](../../releases) 下载对应平台的可执行文件。

> 本项目为纯 Dart 项目，Dart 不支持跨平台编译，各平台产物由 CI 分别构建。

## 使用

双击可执行文件，或在命令行中运行，按提示输入小说链接即可。

- 支持一次输入多个链接（空格分隔），批量打包
- 可选择打包全部或部分分卷
- 多卷可合并为单本

![01](./images/img.png)

![02](./images/img_1.png)

### 阅读器兼容

**多看阅读**：插图支持点击全屏查看

![DuoKan-1](./images/duokan-1.jpg)

**Koodo Reader**

![Koodo-1](./images/koodo-1.png)

## 编译

需要 Dart SDK 3.11 或更高版本。

### Windows

执行项目根目录下的 [compile.bat](./compile.bat)，或手动执行：

```bash
dart compile exe bin/main.dart -o ./build/bili_novel_packer-S.exe
```

### 其他系统

```bash
dart compile exe bin/main.dart -o ./build/bili_novel_packer-S
```

## 缓存与配置

| 项目 | 位置 / 值 | 说明 |
| --- | --- | --- |
| 缓存目录 | `cache/<域名>-<小说ID>/` | 章节与图片缓存，可安全删除 |
| 章节缓存 | `cache/.../chapters/<章节ID>.html` | 删除后对应章节会重新抓取 |
| 图片缓存 | `cache/.../images/<文件名>_<哈希>.bin` | 以 URL 哈希防同名冲突 |
| 打包报告 | 书目录下 `pack-report.json` | 仅在出现缺图/失败章节时生成 |
| 运行日志 | `bili_novel.log` | 请求与错误明细 |
| 文本限速 | 30 次/分钟 | `lib/light_novel/*/` 中的命名常量 |
| 图片限速 | 20 次/分钟 | 同上 |

## 项目结构

```
bin/main.dart                 # 命令行入口与交互
lib/novel_packer.dart         # 打包编排：预取、缓存、进度、报告
lib/cache/                    # 断点续传缓存
lib/epub_packer/              # EPUB 组装（OPF/NCX/Nav/XHTML）
lib/interceptor/              # 限速、重试、重定向、日志拦截器
lib/light_novel/              # 站点适配（哔哩轻小说 / 轻小说文库）
lib/report/                   # 缺图与失败章节报告
lib/util/                     # 工具（文件名、HTML、图片格式等）
test/                         # 单元与回归测试
```

## 常见问题

### 为什么有时打包失败

站点会更新反爬策略。本项目已针对已知变更做适配，若仍失败，请先确认使用的是最新版本，再携带 `bili_novel.log` 中的报错信息提交 Issue。

### 为什么打包速度慢

站点有请求频率限制，过快会被限制访问。本项目已按 文本 30 次/分钟、图片 20 次/分钟 限速，并通过并发预取减少等待。

### 下载到一半没有报错但停住了

已通过请求超时 + 无限重试解决：接收阶段 3 分钟无数据会自动重试，控制台会输出重试提示。若长时间重试无进展，通常是站点暂时不可用。

### 如何修改封面

1. 以 ZIP 方式解压 EPUB 文件
2. 编辑 `OEBPS/content.opf`
3. 添加图片到 `OEBPS/images/` 目录
4. 在 `manifest` 中增加 `<item id="images\000001.jpg" href="images/000001.jpg" media-type="image/jpeg"/>`（文件名改为实际名称）
5. 修改 `<item id="cover-image" ...>` 的 `href` 指向封面图片
6. 重新压缩为 ZIP 并改后缀为 `.epub`

## 致谢与许可

- 原项目：[Montaro2017/bili_novel_packer](https://github.com/Montaro2017/bili_novel_packer)，原作者 Spark
- 本项目在原作者成果基础上继续维护，感谢原作者的付出

使用 [MIT License](./LICENSE)。

> 本项目仅供个人学习与备份使用。请遵守目标网站的服务条款，控制请求频率，不要用于商业用途或大规模分发。
