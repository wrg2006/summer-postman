# 绕一圈就到家 · 夏日邮差

一款用 Godot 4 制作的 3D 驾驶与探索游戏。在直径 375 米的小星球上开拖拉机收集五封信，再回到出发的小屋。送完信后也可以继续自由驾驶。

## Windows 桌面版

前往 [Releases 下载 Windows 64 位版](https://github.com/wrg2006/summer-postman/releases/latest)。

1. 下载并完整解压 summer-postman-windows-x64.zip。
2. 在同一文件夹中双击 SummerPost.exe。请勿将 SummerPost.pck 与程序分开。
3. 若默认渲染模式无法运行，试试兼容模式.cmd。

不需要安装 Godot，也不需要联网。第三方组件声明见发行包中的 NOTICES.txt 和源码目录 godot/assets/NOTICES.txt。

## 操作

- W / S 或上下键：前进、倒车；A / D 或左右键：转向。
- Shift / B：刹车；空格：鸣笛；C：切换驾驶视角。
- G：切换微缩视角；鼠标环视灵敏度可在两种视角中分别设置。
- 鼠标：环视；滚轮：调整跟车距离；F / R：切换正面或回到车后。
- T：时间与天气；M：星球地图；V：拍照；H / Tab：显示或隐藏界面。
- Esc / P：暂停；F11：全屏；N：音乐开关。

## 源码

使用 Godot 4.8 标准版打开 godot/project.godot。等待资源导入后按 F5 运行。项目包含 Windows 和 Web 导出预设。首次导出需在 Godot 中安装对应的导出模板。

网页版：[summerwrg.pages.dev](https://summerwrg.pages.dev/)。