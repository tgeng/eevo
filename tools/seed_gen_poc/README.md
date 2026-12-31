# eevo「6 积木迷你飞船」Seed 生成器与防软锁校验 PoC（exp-09）

纯 Python 3 标准库实现（零第三方依赖），用于在接入 Godot 4 之前，从数学和图论上验证 `eevo` 的周目随机生成不会卡死（`D-04` / `D-05` / `D-18` / `D-23` / `D-24` / `D-25` / `D-26` / `D-40`）。

## 文件说明

- `generator.py`：根据单周目 `seed` 生成包含 6 大重力带舱室、多解通道、动态能力/任务落点、中段破损舱室与双轨 NPC 的迷你飞船。
- `validator.py`：对生成的飞船执行全套红线体检（渐进式推进可达性、中段破船零错失模拟、白名单防破损、旧废除标签拦截、可逆气闸、太空边界线、黑铁球落点安全、多样性统计）。
- `test_seed_gen.py`：200 组随机 Seed 压测 + 确定性/多样性测试 + 各类违规场景反向单测。

## 运行命令行演示

查看不同周目 Seed 长出的飞船 ASCII 重力环地图、能力落点与主/支线互换：

```bash
python3 tools/seed_gen_poc/generator.py --seed eevo-demo-1
python3 tools/seed_gen_poc/generator.py --seed eevo-demo-2
```

如需导出完整 JSON 数据：

```bash
python3 tools/seed_gen_poc/generator.py --seed eevo-demo-1 --json
```

## 运行自动化测试

```bash
python3 tools/seed_gen_poc/test_seed_gen.py -v
```
