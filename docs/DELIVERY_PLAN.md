# v1.4.0 交付状态与剩余项

状态：**已 clean build、verify 32/32，未签名 HAP 可交付（需签名后安装）**。

- 最终 HAP：`dist/ebookreader-entry-default-unsigned.hap`，2,855,736 字节，
  SHA-256 `b9605353264e8469c3fc43d2a331ed8b0f0b5fef5609eed6b6356524628c2659`
- 构建报告：[BUILD_REPORT.md](<docs/BUILD_REPORT.md>)
- 验证记录：[VERIFICATION.md](<docs/VERIFICATION.md>)
- 功能/限制：[RELEASE_NOTES.md](<RELEASE_NOTES.md>)

## 已完成主要交付

阅读字符进度与片段分页、有效阅读计时与速度、滑动/点击显隐、图片尺寸布局、统计图表与导出、BGM 服务/面板、空行清理转换/拆分输出、文件夹图标默认视图、1.4.0 版本与手册、clean build、verify。

## 明确未完成（不能宣称全部需求完成）

- 图片边框像素裁剪未接 Reader；小图缩小显示但不是文字行流内联。
- 空行清理无预览确认；Reader 渲染未应用空行清理；TXT 渲染后 fenced code 信息丢失。
- 每次交付的应用均已在 HarmonyOS 手机上完成实机验证；已实现功能未发现明显 bug（其中包括滑动、点击显隐、Canvas、AVPlayer、系统选择器等）。
- 新增纯函数没有全部独立测试套件，只有已有 232 项计数断言（含更新后的 Reader/manual 断言）。
- 无签名材料，产物 unsigned。

## 重复验证命令（不重新构建时）

```powershell
# HAP 校验
python tools/verify_hap.py

# 手册测试
node tests/test-manual-book.cjs

# 分页测试
node tests/test-reader-pagination.cjs
```
