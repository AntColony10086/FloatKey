# FloatKey

[中文](#中文) | [English](#english)

## 中文

FloatKey 是 macOS 上的一个悬浮按钮，它的作用等同于键盘上的一个键：手指按下时发出"键按下"，抬起时发出"键抬起"。所以单击、双击、长按都会像实体键一样传到当前应用。按钮不会抢走焦点，按键会送到你正在输入的那个文本框。

它适合触屏 Mac，或者手边没有键盘的场景。典型用法是触发输入法的语音输入：先在输入法里把语音快捷键设成某个键，例如 F18 或右 Option，再让 FloatKey 发同一个键。

### 功能

- 按住就是按住键，支持单击、双击、长按
- 不抢焦点，非激活面板，显示在普通窗口之上
- 手指、触控笔、鼠标都能用
- 可选按键：左右 Option、右 Command、右 Control、右 Shift、Fn、F13 到 F20，也可以填任意虚拟键码
- 可以拖动，位置会被记住
- 防止按键卡住：按住超过 2 分钟、屏幕睡眠、切换用户或退出时，会自动发一次"键抬起"

### 要求

- macOS 14 或更新版本
- Xcode Command Line Tools（`xcode-select --install`），用来编译
- 「辅助功能」权限：任何程序要模拟按键，都需要这个权限

### 安装

```sh
git clone https://github.com/AntColony10086/FloatKey.git
cd FloatKey
./scripts/install.sh
```

脚本会编译程序，安装到 `~/Applications/FloatKey.app`，并设置成登录后自动启动。

第一次运行时，按钮显示为橙色的 **!**。请到「系统设置 → 隐私与安全性 → 辅助功能」打开 FloatKey 的开关。如果列表里没有 FloatKey，点 **＋** 把 `~/Applications/FloatKey.app` 加进去。授权后，按钮会变成黑色的 🎤。

### 使用

状态栏里有一个 ◉ 图标，点开后有这些选项：

- **按键**：选择按钮发哪个键
- **移动悬浮球**：按钮变成蓝色后拖到新位置，再点一次这个菜单就固定了
- **隐藏 / 显示悬浮球**
- **退出 FloatKey**：直到下次登录才会再启动

按钮颜色的含义：黑色是就绪，红色是正在按住，蓝色是移动模式，橙色 **!** 是缺少辅助功能权限。

其他设置用 `defaults` 修改，改完要重启 FloatKey：

```sh
defaults write local.floatkey Key f18        # 按键名或数字键码
defaults write local.floatkey Label "🎙"     # 按钮上显示的文字
defaults write local.floatkey Size 72        # 按钮直径，单位是点
defaults write local.floatkey MaxHold 60     # 按住多少秒后自动松开
launchctl kickstart -k gui/$(id -u)/local.floatkey
```

### 卸载

```sh
./scripts/uninstall.sh          # 保留设置
./scripts/uninstall.sh --purge  # 连设置一起删除
```

### 已知限制

- 程序用的是 ad-hoc 签名。重新编译后二进制会变，macOS 可能会要求重新授予辅助功能权限。遇到这种情况，在列表里把 FloatKey 删掉再加回去。
- 模拟出来的 Fn 键可能无法触发系统的地球键功能，因为这类功能由硬件驱动层处理。用来当普通快捷键没有问题。
- 普通键按住时不会自动连发。
- 有些程序会忽略模拟按键，这种情况 FloatKey 无能为力。

### 原理

- 按钮是一个 `NSPanel`，样式为 `.nonactivatingPanel`，并且不能成为 key window，所以点它不会改变焦点。
- 触摸通过 `NSGestureRecognizer` 接收（`allowedTouchTypes = .direct`），这样直接触屏也能拿到按下和抬起事件。
- 按键用 `CGEvent` 发到 `cghidEventTap`。修饰键作为 `flagsChanged` 事件发送，并带上区分左右的设备位，所以程序能分清左 Option 和右 Option。

## English

FloatKey is a floating on-screen button for macOS that behaves like one key on a keyboard. Touch down sends key down and touch up sends key up, so taps, double-taps and long presses reach the focused app the same way a real key would. The button never takes focus, so the key goes to the text field you were typing in.

It is made for touchscreen Macs and for times when no keyboard is attached. A typical use is triggering an input method's voice input. Set the voice shortcut to some key, such as F18 or Right Option, and have FloatKey send that key.

### Features

- Press and hold, tap, double-tap and long press, all like a physical key
- Non-activating panel that floats above normal windows and does not steal focus
- Works with a finger, a stylus or a mouse
- Keys: Left/Right Option, Right Command, Right Control, Right Shift, Fn, F13 to F20, or any virtual key code
- Draggable, and the position is remembered
- Never leaves a key stuck down: it releases the key after 2 minutes of holding, on display sleep, on user switch and on quit

### Requirements

- macOS 14 or later
- Xcode Command Line Tools (`xcode-select --install`) to build
- Accessibility permission, which every app needs to post key events

### Install

```sh
git clone https://github.com/AntColony10086/FloatKey.git
cd FloatKey
./scripts/install.sh
```

The script builds FloatKey, installs it to `~/Applications/FloatKey.app` and starts it at every login.

On first launch the button shows an orange **!**. Turn FloatKey on in System Settings → Privacy & Security → Accessibility. If FloatKey is not listed, use **+** to add `~/Applications/FloatKey.app`. Once permission is granted, the button turns into a black 🎤.

### Use

The ◉ item in the menu bar has these options:

- **按键 (Key)**: which key the button sends
- **移动悬浮球 (Move)**: the button turns blue; drag it, then choose the item again to lock it in place
- **隐藏 / 显示悬浮球 (Hide / Show)**
- **退出 FloatKey (Quit)**: it stays off until the next login

Button colors: black means ready, red means held, blue means move mode, and an orange **!** means Accessibility permission is missing.

Other settings are changed with `defaults` and take effect after a restart:

```sh
defaults write local.floatkey Key f18        # key name or numeric key code
defaults write local.floatkey Label "🎙"     # text on the button
defaults write local.floatkey Size 72        # diameter in points
defaults write local.floatkey MaxHold 60     # seconds before a held key is released
launchctl kickstart -k gui/$(id -u)/local.floatkey
```

### Uninstall

```sh
./scripts/uninstall.sh          # keep settings
./scripts/uninstall.sh --purge  # remove settings too
```

### Known limitations

- The app is ad-hoc signed. A rebuild changes the binary, and macOS may ask for Accessibility permission again. If that happens, remove FloatKey from the list and add it back.
- A synthetic Fn key may not trigger system Globe-key features, which are handled at the hardware driver level. It works as an ordinary shortcut key.
- Ordinary keys do not auto-repeat while held.
- Some apps ignore synthetic key events, and FloatKey cannot change that.

### How it works

- The button is an `NSPanel` with `.nonactivatingPanel` that refuses to become the key window, so touching it leaves focus where it was.
- Touches come in through an `NSGestureRecognizer` with `allowedTouchTypes = .direct`, so a direct touchscreen delivers both down and up events.
- Keys are posted as `CGEvent`s to `cghidEventTap`. Modifiers are sent as `flagsChanged` events with the device-dependent left/right bits, so apps can tell Left Option from Right Option.

## License

[MIT](LICENSE)
