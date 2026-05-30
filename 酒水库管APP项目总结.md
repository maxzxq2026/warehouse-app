# 酒水库管 APP 项目总结

> 项目周期：2026年5月
> 技术栈：Flutter + SQLite + Riverpod
> 版本：v16（迭代16个版本）

---

## 一、最终产品概览

| 项目 | 内容 |
|------|------|
| 名称 | 酒水库管 |
| 类型 | 纯单机离线 Android APP |
| 技术栈 | Flutter + SQLite + Riverpod |
| 核心功能 | 入库、出库（批量FIFO）、报损、效期预警、库存台账、调拨、Excel导出 |
| 版本 | v16（迭代了16个版本） |

---

## 二、技术架构

```
┌─────────────────────────────────────┐
│              UI 层                   │
│  首页看板 / 入库 / 出库 / 报损       │
│  效期查询 / 库存台账 / 调拨          │
│  设置 / 备份 / Excel导出            │
├─────────────────────────────────────┤
│           状态管理层                 │
│  Riverpod (FutureProvider)          │
│  riskDashboardProvider              │
│  recentTransactionsProvider         │
│  inventorySummaryProvider           │
├─────────────────────────────────────┤
│           数据层                     │
│  SQLite (sqflite)                   │
│  5张表: products, batches,          │
│  inventory_transactions,            │
│  transfers, settings                │
├─────────────────────────────────────┤
│           工具层                     │
│  QuantityConverter 箱瓶换算          │
│  DateFormatter 日期处理             │
│  ExcelExporter 导出                 │
│  BackupManager 备份恢复             │
└─────────────────────────────────────┘
```

---

## 三、数据库设计（5张表）

| 表名 | 用途 | 关键字段 |
|------|------|----------|
| products | 货品主表 | name, spec_per_box, low_stock_threshold |
| batches | 批次表 | product_id, batch_code, expiry_date, quantity_bottles |
| inventory_transactions | 流水记录 | type(in/out/damage/transfer), unit(box/bottle) |
| transfers | 调拨记录 | from_location, to_location |
| settings | 系统设置 | store_name, near_expiry_days |

**核心设计原则：底层全部以瓶（整数）存储，禁止浮点数。**

---

## 四、迭代过程中解决的关键问题

### 🔴 架构类

| 问题 | 解决方案 |
|------|----------|
| 白屏打不开 | main() 中加 try-catch + WidgetsFlutterBinding.ensureInitialized() |
| 数据更新不及时 | Provider 加 .autoDispose + 操作后 ref.invalidate() |
| 出库/报损后加载失败 | INNER JOIN → LEFT JOIN + COALESCE 兜底 null |
| 全局加载慢 | 数据库加索引 + WAL模式 + 分页加载(每次10条) |

### 🟡 业务逻辑类

| 问题 | 解决方案 |
|------|----------|
| 出库只能一种酒 | 改为购物车模式，批量FIFO扣减 |
| 批次扣完不清零 | quantity_bottles ≤ 0 时 DELETE 批次 |
| 日期判断不生效 | SQLite字符串比较 → Dart端 DateTime.parse 比较 |
| 产品名截断 | 改为搜索+选择，填入完整名称 |
| 库存预警一刀切 | 改为每个产品独立设置预警线(箱) |

### 🟢 UI/交互类

| 问题 | 解决方案 |
|------|----------|
| 单位不统一 | UnitInput 组件，操作时选箱/瓶，展示时按原单位显示 |
| 看板不能点击 | 加 BottomSheet 详情弹窗 |
| Excel 导出找不到 | 存到手机「下载」文件夹 |
| 日期选择器英文 | 加 flutter_localizations 中文本地化 |

---

## 五、核心代码模式

### 1. FIFO 出库扣减

```dart
for (final batch in batches) {
  if (remaining <= 0) break;
  final deduct = remaining > batchQty ? batchQty : remaining;
  if (newQty <= 0) {
    await txn.delete('batches', where: 'id = ?', whereArgs: [batchId]);
  }
  remaining -= deduct;
}
```

### 2. 安全日期解析

```dart
static DateTime? tryParseDBDate(dynamic value) {
  final str = value.toString().trim();
  if (str.length == 10) return DateTime.parse(str);
  if (str.contains('T')) return DateTime.parse(str);
  if (str.length > 10) return DateTime.parse(str.substring(0, 10));
  return null;
}
```

### 3. Provider 刷新模式

```dart
ref.invalidate(riskDashboardProvider);
ref.invalidate(recentTransactionsProvider);
ref.invalidate(inventorySummaryProvider);
```

### 4. 分页加载模式

```dart
List<Map> _items = [];
int _currentPage = 0;
bool _hasMore = true;
Future<void> _loadPage() async {
  final results = await db.query(..., limit: 10, offset: _currentPage * 10);
  _items.addAll(results);
  _currentPage++;
  if (results.length < 10) _hasMore = false;
}
```

---

## 六、项目经验教训

| 教训 | 说明 |
|------|------|
| 先诊断再修 | 不要猜，先加 debugPrint 看真实数据 |
| 数据库字段名下划线风格 | spec_per_box 不是 specPerBox |
| LEFT JOIN 优于 INNER JOIN | 关联数据可能被删，INNER JOIN 导致整行消失 |
| null 兜底永远不能省 | COALESCE + as int? ?? 默认值 |
| SQLite 日期用字符串比较风险大 | 改用 Dart 端比较更稳 |
| Provider 缓存是双刃剑 | 不加 autoDispose 就返回旧数据 |
| 每页10条分页加载 | 全量加载是性能杀手 |
| Flutter 本地化只需三行配置 | locale + 三个 Delegates |

---

## 七、版本演进路线

```
v1  → 项目骨架 + 主题 + 路由
v2  → 数据库 + Model + 工具类
v3  → 公共组件
v4  → 入库 + 出库 + 报损
v5  → 效期查询 + 库存台账
v6  → 调拨 + 首页看板 + 设置 + 备份
v7  → 权限移除 + 构建APK
v8  → 修白屏
v9  → 批次自动生成
v10 → FIFO批量出库 + 分页加载
v11 → 日期判断修复(诊断页面)
v12 → 看板实时刷新 + 可点击详情
v13 → 批量出库购物车 + 按产品设预警线
v14 → 产品名完整选择 + Excel导出
v15 → Excel导出路径修复 + 存储权限
v16 → 报损搜索 + 移除诊断页
```

---

## 八、项目总结

**一个看似简单的离线库存APP，实际迭代了16个版本才稳定。**

每次用户反馈都是真实的边界场景，只有真机实测才能发现。提示词写得越精确，Claude Code 输出的质量越高。

关键方法论：
1. **需求拆批次** — 7个批次按依赖顺序逐步构建
2. **诊断先行** — 遇到问题先加调试页面看真实数据
3. **不覆盖旧版** — 每次构建保留历史APK作为备份
4. **技能沉淀** — 将踩过的坑总结为可复用的 Skill

---

---

# 生成的 Skills 技能总结

基于本项目经验，更新了以下 3 个可复用技能：

---

## Skill 1：flutter-offline-app-dev

**用途：** 构建 Flutter 离线 APP + 生成 Claude Code 分批提示词

| 新增章节 | 说明 |
|----------|------|
| Unit Tracking in Transactions | 用户选箱就存箱，选瓶就存瓶，展示时按原单位 |
| Per-Entity Configurable Thresholds | 每种酒独立预警线，不是全局一刀切 |
| Chinese Localization (3 Lines) | DatePicker 中文化只需 3 行配置 |
| Shopping Cart Pattern | 批量出库的购物车模式 |
| Excel Export to Download Folder | 导出到手机下载文件夹 + 存储权限 |

---

## Skill 2：claude-code-iterative-debug

**用途：** 生成迭代式调试修复的 Claude Code 提示词

| 新增章节 | 说明 |
|----------|------|
| Diagnosis Screen Pattern | 不猜，先建调试页面看真实数据 |
| LEFT JOIN + COALESCE | 关联数据被删后 INNER JOIN 导致整行消失 |
| specPerBox Defaulting Pitfall | 装箱规格为 null/0/1 时显示错误 |

---

## Skill 3：batched-dev-prompts

**用途：** 生成分批复制粘贴的 Claude Code 开发提示词

| 新增规则 | 说明 |
|----------|------|
| 诊断页面先行 | 用户说"还是不好使"时，上次没找到真根因 |
| APK 永不覆盖 | 用户明确要求保留旧版作为备份 |

---

## 三个技能的核心价值

| 技能 | 下次什么时候用 |
|------|---------------|
| flutter-offline-app-dev | 做任何 Flutter + SQLite 离线 APP |
| claude-code-iterative-debug | APP 有 bug 需要生成修复提示词 |
| batched-dev-prompts | 需要给 Claude Code 分批喂提示词做项目 |

**下次遇到类似项目，这三个技能会自动加载，踩过的坑不会再踩。**