# FloatKey

[中文](#中文) | [English](#english)

## 中文

FloatKey 是 macOS 上的一个悬浮按钮，它的作用等同于键盘上的一个键或一组组合键：手指按下时发出"键按下"，抬起时发出"键抬起"。所以单击、双击、长按都会像实体键一样传到当前应用。按钮不会抢走焦点，按键会送到你正在输入的那个文本框。

它适合触屏 Mac，或者手边没有键盘的场景。典型用法是触发输入法的语音输入：先在输入法里把语音快捷键设成某个键，例如 F18 或右 Option，再让 FloatKey 发同一个键。

### 手势

一个按钮可以做多件事，每种手势分开设置：

| 手势 | 怎么按 | 例子 |
|---|---|---|
| 按住 | 按住不放，一直按着就一直按着键 | 输入法的"按住说话"键，例如右 Option |
| 单击 | 点一下 | 默认和按住是同一个键 |
| 双击 | 快速点两下 | 回车 ↩ |
| 三击 | 快速点三下 | 空格 |
| 上滑 / 下滑 / 左滑 / 右滑 | 按下后朝一个方向滑一下 | 复制 ⌘C、粘贴 ⌘V、撤销 ⌘Z |

每种手势都可以录制任意按键或组合键，也可以从常用列表里选（回车、空格、删除、复制、粘贴、全选、撤销、方向键等），或者设成「无」。

**按下立即按键**（默认开启）：手指一碰，按住的键就立刻按下，没有延迟，所以按住说话很跟手。如果这一下其实是双击、三击或滑动，FloatKey 会先松开按住的键，再发送对应的键。这个功能要求单击是「同按住的按键」或「无」，因为每次按下都会先短按一下按住的键。可以在菜单里关闭，关闭后要按住 0.25 秒才算按住。

单击要等 0.3 秒，确认后面没有第二下。如果最多只设到双击，第二下松开就立刻发送。

**滑动后不松手，连续发送**：滑动之后手指不离开屏幕，就会像按住实体键一样连续发送这个滑动的键，比如左滑设成删除时，不松手就一直删除。第一次重复前的等待和重复的速度跟系统「键盘」设置里的「重复前延迟」和「按键重复」一样（默认 0.5 秒后开始，每秒 12 次）。默认只有适合连按的键会连续发送：删除、方向键、空格、撤销、重做；复制、粘贴、回车默认不会，以免不小心粘贴很多次。每个滑动都可以在菜单里单独打开或关闭「滑动后不松手：连续发送」。

**按钮图标**：菜单里的「按钮图标」可以从一组表情和符号里选，也可以「自定义文字或表情…」输入 1 到 3 个字符，比如 说、Go、🐱。

**图标和动效**：单击、双击、三击或滑动时，按钮上会换成对应的图标（回车 ↩、空格 ␣、删除 ⌫、撤销 ↶、复制 📋、粘贴 📥 等），并且轻轻弹一下、闪一下绿色。松手后大约 0.35 秒恢复原来的图标。动效用 Core Animation 实现，只在状态变化时运行，按钮静止时不占 CPU。

### 功能

- 按住就是按住键，支持单击、双击、长按
- 不抢焦点，非激活面板，显示在普通窗口之上
- 手指、触控笔、鼠标都能用
- **录制按键**：在菜单里点「录制按键…」，然后在键盘上按下你想要的键。可以是单个键（A、F18、回车），也可以是组合键（⌘⇧V），或者单独一个修饰键（右 Option）
- 也可以从「常用按键」里直接选：左右 Option、右 Command、右 Control、右 Shift、Fn、F13 到 F20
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

状态栏里有一个 ◉ 图标，点开后从上到下是：

1. **⚠️ 未授权**：只在缺少辅助功能权限时出现，点它打开设置
2. **隐藏 / 显示悬浮球**
3. **移动悬浮球**：按钮变成蓝色后拖到新位置，再点「完成移动」就固定了
4. **点按**：按住、单击、双击、三击
5. **滑动**：上滑、下滑、左滑、右滑

   每个手势后面显示现在的设置，点进去可以：
   - **录制按键…**：悬浮球变成紫色 ⌨ 后，在键盘上按下要录制的键或组合键，录好后会提示「已录制：…」。录制期间按的键不会输入到其他程序里。点一下悬浮球，或者 15 秒内不按任何键，就会取消
   - 从常用按键里直接选
   - **同按住的按键**、**无**
   - 滑动还有 **滑动后不松手：连续发送**
6. **选项**：按下立即按键、按钮图标
7. **退出 FloatKey**：直到下次登录才会再启动。最下面显示版本号

按钮颜色的含义：黑色是就绪，红色是正在按住（按钮会稍微放大），绿色闪一下是单击、双击、三击或滑动已发送，紫色是正在录制，蓝色是移动模式，橙色 **!** 是缺少辅助功能权限。

其他设置用 `defaults` 修改，改完要重启 FloatKey：

```sh
defaults write local.floatkey Size 72        # 按钮直径，单位是点
defaults write local.floatkey MaxHold 60     # 按住多少秒后自动松开
launchctl kickstart -k gui/$(id -u)/local.floatkey
```

### 卸载

```sh
./scripts/uninstall.sh          # 保留设置
./scripts/uninstall.sh --purge  # 连设置和本地签名证书一起删除
```

### 已知限制

- 安装脚本会在本机生成一个自签名证书（放在 `~/Library/FloatKey`），以后每次编译都用它签名。这样辅助功能权限是和证书绑定的，重新编译、升级都不用重新授权。从 0.1 升级时需要重新授权一次。
- 模拟出来的 Fn 键可能无法触发系统的地球键功能，因为这类功能由硬件驱动层处理。用来当普通快捷键没有问题。
- 普通键按住时不会自动连发。
- 有些程序会忽略模拟按键，这种情况 FloatKey 无能为力。

### 原理

- 按钮是一个 `NSPanel`，样式为 `.nonactivatingPanel`，并且不能成为 key window，所以点它不会改变焦点。
- 触摸通过 `NSGestureRecognizer` 接收（`allowedTouchTypes = .direct`），这样直接触屏也能拿到按下和抬起事件。
- 按键用 `CGEvent` 发到 `cghidEventTap`。修饰键作为 `flagsChanged` 事件发送，并带上区分左右的设备位，所以程序能分清左 Option 和右 Option。

## English

FloatKey is a floating on-screen button for macOS that behaves like one key, or one key combination, on a keyboard. Touch down sends key down and touch up sends key up, so taps, double-taps and long presses reach the focused app the same way a real key would. The button never takes focus, so the key goes to the text field you were typing in.

It is made for touchscreen Macs and for times when no keyboard is attached. A typical use is triggering an input method's voice input. Set the voice shortcut to some key, such as F18 or Right Option, and have FloatKey send that key.

### Gestures

One button can do several things, each set separately:

| Gesture | How | Example |
|---|---|---|
| Hold (按住) | press and keep the finger down; the keys stay down as long as it does | an input method's push-to-talk key, e.g. Right Option |
| Tap (单击) | tap once | by default, the hold's keys |
| Double tap (双击) | tap twice quickly | Return ↩ |
| Triple tap (三击) | tap three times quickly | Space |
| Swipe up / down / left / right | press and flick in one direction | Copy ⌘C, Paste ⌘V, Undo ⌘Z |

Each gesture can record any key or combination, pick from a list of common ones (Return, Space, Delete, Copy, Paste, Select All, Undo, arrows, ...), or do nothing.

**Press at once** (on by default): the hold's keys go down the moment the finger does, with no delay, so push-to-talk feels immediate. If the touch turns out to be a double or triple tap or a swipe, FloatKey lets the hold's keys up first and then sends that gesture's keys. This needs the single tap to be "same as hold" or "nothing", because every touch starts with a short press of the hold's keys. It can be turned off in the menu; then a press counts as a hold after 0.25 s.

A single tap waits 0.3 s for a second one. If nothing past a double tap is set, the second tap is sent the moment the finger lifts.

**Swipe and hold to repeat**: keep the finger down after a swipe and its keys repeat like a held key, e.g. a left swipe set to Delete keeps deleting. The delay and rate are the system's Keyboard settings (Delay until repeat, Key repeat rate; 0.5 s then 12 per second by default). By default only keys a keyboard would sensibly repeat do so: Delete, arrows, Space, Undo, Redo. Copy, Paste and Return do not, so a held swipe never pastes many times by surprise. Each swipe has its own 滑动后不松手：连续发送 (repeat while held) switch in the menu.

**Button icon**: 按钮图标 (Button Icon) in the menu picks from a set of emoji and symbols, or 自定义文字或表情… (custom) takes 1 to 3 characters of your own, e.g. 说, Go, 🐱.

**Icons and animation**: a tap or swipe shows its keys on the button (↩, ␣, ⌫, ↶, 📋, 📥, ...) with a short pop and a green flash, and the usual icon returns about 0.35 s after the finger lifts. The animation is Core Animation that runs only when the state changes; the button uses no CPU while it sits still.

### Features

- Press and hold, tap, double-tap and long press, all like a physical key
- Non-activating panel that floats above normal windows and does not steal focus
- Works with a finger, a stylus or a mouse
- **Record a key**: choose 录制按键… (Record Key) in the menu and press what you want on the keyboard: one key (A, F18, Return), a combination (⌘⇧V), or a modifier on its own (Right Option)
- Or pick from 常用按键 (Common Keys): Left/Right Option, Right Command, Right Control, Right Shift, Fn, F13 to F20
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

The ◉ item in the menu bar, from top to bottom:

1. **⚠️ 未授权 (Not permitted)**: only when Accessibility permission is missing; opens the setting
2. **隐藏 / 显示悬浮球 (Hide / Show)**
3. **移动悬浮球 (Move)**: the button turns blue; drag it, then choose 完成移动 (Done) to lock it in place
4. **点按 (Taps)**: hold, tap, double tap, triple tap
5. **滑动 (Swipes)**: up, down, left, right

   Each gesture shows its current keys, and opens to:
   - **录制按键… (Record Key)**: the button turns purple ⌨; press a key or combination on the keyboard and a hint confirms what was recorded. Keys pressed while recording are not typed into other apps. Touch the button, or wait 15 seconds, to cancel
   - a list of common keys
   - **同按住的按键 (same as hold)**, **无 (nothing)**
   - for swipes, **滑动后不松手：连续发送 (repeat while held)**
6. **选项 (Options)**: press at once, button icon
7. **退出 FloatKey (Quit)**: it stays off until the next login. The version is shown below it

Button colors: black means ready, red means held (the button grows a little), a green flash means a tap or swipe was sent, purple means recording, blue means move mode, and an orange **!** means Accessibility permission is missing.

Other settings are changed with `defaults` and take effect after a restart:

```sh
defaults write local.floatkey Size 72        # diameter in points
defaults write local.floatkey MaxHold 60     # seconds before a held key is released
launchctl kickstart -k gui/$(id -u)/local.floatkey
```

### Uninstall

```sh
./scripts/uninstall.sh          # keep settings
./scripts/uninstall.sh --purge  # remove settings and the local signing certificate too
```

### Known limitations

- The install script creates a self-signed certificate on your Mac (in `~/Library/FloatKey`) and signs every build with it, so the Accessibility permission is tied to the certificate and survives rebuilds and updates. Upgrading from 0.1 needs the permission granted once more.
- A synthetic Fn key may not trigger system Globe-key features, which are handled at the hardware driver level. It works as an ordinary shortcut key.
- Ordinary keys do not auto-repeat while held.
- Some apps ignore synthetic key events, and FloatKey cannot change that.

### How it works

- The button is an `NSPanel` with `.nonactivatingPanel` that refuses to become the key window, so touching it leaves focus where it was.
- Touches come in through an `NSGestureRecognizer` with `allowedTouchTypes = .direct`, so a direct touchscreen delivers both down and up events.
- Keys are posted as `CGEvent`s to `cghidEventTap`. Modifiers are sent as `flagsChanged` events with the device-dependent left/right bits, so apps can tell Left Option from Right Option.

## Development

```sh
swiftc Sources/FloatKey.swift Tests/main.swift -o build/tests && build/tests
```

The tests cover gesture timing (holds, single/double/triple taps, swipes, and how they mix), recording (combinations, lone modifiers, left/right sides, the Globe key, FloatKey's own events), the order of posted events, and reading settings from earlier versions. They need no permission.

## License

[MIT](LICENSE)
