# 酒水仓库管理 APP

A Flutter/Dart Android project for beverage warehouse management, with a basic app and an enterprise app listed in the repository README. The supplied file inventory includes product, batch, stock-out, transaction, transfer, and settings models, plus inventory, expiry, ledger, transfer, and risk-dashboard providers. It also lists damage, expiry, home, and backup screens. Confirm the exact workflows and which edition includes each feature before relying on them in production.

## Screenshots to add

- `[Screenshot: home dashboard with current inventory summary — save as docs/screenshots/home.png]`
- `[Screenshot: product/batch inventory and expiry view — save as docs/screenshots/inventory-expiry.png]`
- `[Screenshot: transfer, stock-out, or ledger workflow — save as docs/screenshots/stock-workflow.png]`
- `[Screenshot: backup screen and restore options — save as docs/screenshots/backup.png]`

## Install and use

The repository README identifies Flutter/Dart and Android, and lists `warehouse_app/` (basic edition) and `warehouse_enterprise/` (enterprise edition), with APK names `酒水库管-v19.apk` and `酒水企业-v20.apk`. The supplied file snapshot does not include the enterprise source tree, APK files, or the referenced project summary document. Ask the maintainer to verify which assets are currently published and document installation and Android requirements.

For the listed Flutter app source, use a Flutter SDK compatible with the project and follow the standard Flutter Android build flow. Exact commands, signing, data migration, and backup/restore instructions should be supplied by the maintainer.

## FAQ

**Is this a general warehouse system?** The repository describes beverage warehouse management; do not assume support for other industries.

**What features are present?** The file list shows inventory, product, expiry, ledger, transfer, risk dashboard, damage, and backup-related code. Edition boundaries and detailed workflows need confirmation.

**Are APKs included?** They are named in the README, but are absent from the supplied file list. Check the repository releases or ask the maintainer.

## License

No license is listed in the supplied metadata. Confirm the project's license before reuse or redistribution.

---

# 中文说明

这是一个 Flutter/Dart 酒水仓库管理 Android 项目。仓库 README 列出了基础版和企业版。提供的文件清单中包含商品、批次、出库、交易、调拨和设置模型，以及库存、效期、台账、调拨、风险看板相关 provider；另有损耗、效期、首页和备份屏幕。具体流程及各版本功能归属，请维护者确认。

## 截图占位

- `[截图：含库存概览的首页看板，保存为 docs/screenshots/home.png]`
- `[截图：商品/批次库存及效期页面，保存为 docs/screenshots/inventory-expiry.png]`
- `[截图：调拨、出库或台账操作流程，保存为 docs/screenshots/stock-workflow.png]`
- `[截图：备份页面及恢复选项，保存为 docs/screenshots/backup.png]`

## 安装与使用

README 标注技术栈为 Flutter/Dart、Android，并列出 `warehouse_app/`（基础版）和 `warehouse_enterprise/`（企业版），以及 `酒水库管-v19.apk` 和 `酒水企业-v20.apk` 两个安装包名称。但提供的文件快照没有企业版源码目录、APK 文件或 README 引用的项目总结文档。请维护者核实当前发布内容，并补充安装方式和 Android 要求。

对于清单中列出的 Flutter 应用源码，请使用与项目兼容的 Flutter SDK，按 Flutter Android 项目流程构建。签名、数据迁移、备份/恢复等具体步骤需要维护者提供。

## 常见问题

**这是通用仓库系统吗？** 仓库定位为酒水仓库管理，不应假定支持其他行业。

**有哪些功能？** 文件清单显示库存、商品、效期、台账、调拨、风险看板、损耗和备份相关代码。各版本功能差异及操作细节需维护者确认。

**仓库包含 APK 吗？** README 提到 APK 名称，但它们不在提供的文件清单中。请检查当前 Releases 或询问维护者。

## 许可证

提供的元数据没有标出许可证。复用或再分发前请确认项目许可证。

