# dotfiles — OpenCode + Git giống nhau giữa các máy

Mục tiêu: máy ở nhà và máy ở cty chạy **cùng một môi trường làm việc** — cùng
`AGENTS.md`, agent, command, skill, plugin, theme, cài đặt TUI và `.gitconfig`.
Sửa ở máy nào thì máy kia `pull` về là giống.

## Trao đổi máy kiểu ChatGPT (double-click là xong)

Cả 2 lệnh đều có sẵn file `.bat` trên **Desktop** (bất kỳ máy nào đã bootstrap):
double-click `handoff.bat` khi xong việc, double-click `pickup.bat` khi sang
máy kia — không cần gõ lệnh nào.

Xong việc ở máy này (đóng OpenCode lại cũng được — session nằm trong service,
không mất):

```powershell
& "$HOME\.config\opencode\handoff.ps1"   # hoặc double-click handoff.bat
# export phiên đang mở / mới nhất + config + workspace, commit, push
# chỉ định phiên khác: handoff.ps1 -Session <id>
```

Sang máy kia:

```powershell
& "$HOME\.config\opencode\pickup.ps1"    # hoặc double-click pickup.bat
# pull + áp config + pull/clone workspace + import phiên + mở lại TUI
```

- **Workspace** `%USERPROFILE%\opencode` = 1 repo private duy nhất
  (`github.com/yourue1/opencode`) chứa các project nhẹ; handoff tự commit +
  push, pickup tự pull (lần đầu trên máy mới thì tự clone).
- `handoff.ps1` tự chọn phiên: ưu tiên phiên đang chạy (khi gọi từ trong
  opencode), không có thì lấy phiên cập nhật gần nhất.
- `pickup.ps1` import session về **đúng thư mục gốc**; nếu thư mục thuộc user
  của máy kia (`C:\Users\<user máy kia>\...`) thì tự map sang user máy này,
  không thấy thì về home.
- Chỉ 1 máy làm việc tại 1 thời điểm thì không bao giờ xung đột.
- Sau lần chạy `pickup.ps1` đầu tiên, 2 máy đã cùng script — từ đó mỗi lần
  chuyển máy chỉ cần 2 cú double-click.

## Cái gì được sync

| Trên máy (live) | Trong repo | Ghi chú |
|---|---|---|
| `~/.config/opencode/AGENTS.md` | `opencode/AGENTS.md` | luật vận hành toàn cục |
| `~/.config/opencode/opencode.json(c)` | `opencode/opencode.json(c)` | config server, agent mặc định |
| `~/.config/opencode/cli.json` | `opencode/cli.json` | theme, keybinds, giao diện TUI |
| `agents/`, `commands/`, `skills/`, `plugins/`, `plugin/`, `themes/` | `opencode/<tên>/` | định nghĩa agent, lệnh, skill, plugin, theme |
| `~/.gitconfig` | `git/.gitconfig` | chỉ key dùng chung |
| `sessions/<id>.json` | `sessions/` | tuỳ chọn, chỉ khi `-WithSession` |

**Không bao giờ sync:** `service.json` (chứa mật khẩu service), token/auth
(`opencode auth login` lại trên từng máy), `node_modules`, log, `_state/`, `_data/`.

## Máy đang dùng repo (lệnh gốc, thủ công)

Đây là các lệnh thành phần nếu muốn điều khiển từng bước (bình thường chỉ cần
`handoff.ps1` / `pickup.ps1` ở trên):

```powershell
cd ~\.config\opencode

git pull              # lấy thay đổi từ máy kia
.\bootstrap.ps1       # áp vào máy: backup file cũ, merge .gitconfig, import session mới nhất
```

Sửa config xong thì đẩy lên:

```powershell
.\sync-out.ps1                  # copy live -> repo, commit, push
.\sync-out.ps1 -Check           # chỉ xem máy có lệch repo không
.\sync-out.ps1 -WithSession     # kèm export phiên (mặc định tắt)
```

`sync-out.ps1` tự quét credential trước khi commit: thấy token là dừng, không push.

## Máy mới

1. Cài Git và OpenCode.
2. Clone đúng vào thư mục config rồi chạy bootstrap:

```powershell
git clone https://github.com/yourue1/dotfiles "$env:USERPROFILE\.config\opencode"
cd "$env:USERPROFILE\.config\opencode"
.\bootstrap.ps1
```

Nếu `~/.config/opencode` đã tồn tại (OpenCode vừa chạy lần đầu), clone ra chỗ
khác rồi bootstrap từ đó — script sẽ copy vào đúng chỗ và backup file cũ:

```powershell
git clone https://github.com/yourue1/dotfiles C:\Tools\dotfiles
powershell -ExecutionPolicy Bypass -File C:\Tools\dotfiles\bootstrap.ps1
```

3. Đăng nhập lại provider (token không nằm trong repo):

```powershell
opencode auth login
opencode models
```

4. Mở lại phiên cũ (nếu có export trong `sessions/`):

```powershell
opencode -s <session-id>
```

## Ghi chú

- Chiều đồng bộ là **live → repo** khi chạy `sync-out.ps1`, nên đừng sửa trực tiếp
  file trong `opencode/` (lần sync sau sẽ ghi đè). Muốn sửa: sửa file live
  (`~/.config/opencode/AGENTS.md`, ...) rồi chạy `.\sync-out.ps1`; hoặc sửa trong
  repo rồi chạy `.\bootstrap.ps1` để đẩy ra live.
- `bootstrap.ps1` tạo `*.bak-<timestamp>` trước khi ghi đè; xong việc xoá được.
- `core.editor` là per-machine: bootstrap chỉ set `code --wait` khi máy có VS Code,
  và `sync-out.ps1` bỏ key này khi ghi `git/.gitconfig`.
- Nếu máy chỉ cài OpenCode Desktop (không có lệnh `opencode`), bootstrap tự tạo
  shim `%LOCALAPPDATA%\opencode\bin\opencode.cmd` và thêm vào PATH.
- Repo nên để **private** vì `sessions/` là transcript đầy đủ. Nếu buộc public:
  `.\sync-out.ps1 -WithSession -Sanitize` để redact nội dung.
- Repo nằm ngay tại `~/.config/opencode` là cách gọn nhất: `git pull` để cập nhật,
  `.\sync-out.ps1` để publish, không có bản copy thứ hai nào bị lệch.
