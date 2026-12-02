# dotfiles — môi trường OpenCode + Git

Bộ cấu hình tối thiểu để dựng lại môi trường làm việc OpenCode trên máy khác trong ~1 phút.

## Nội dung

| Đường dẫn | Là gì | Đích trên máy mới |
|---|---|---|
| `opencode/AGENTS.md` | bộ luật vận hành toàn cục | `~/.config/opencode/AGENTS.md` |
| `opencode/opencode.json` | config chính (default_agent: planner) | `~/.config/opencode/opencode.json` |
| `opencode/agents/*.md` | agent `planner`, `builder` | `~/.config/opencode/agents/` |
| `git/.gitconfig` | user, editor, defaultBranch, LFS | `~/.gitconfig` |
| `sessions/*.json` | export phiên chat để đọc tiếp trên máy khác | import bằng `opencode session import` |

**Không** commit: `~/.config/opencode/service.json` (chứa secret của background service, mỗi máy một khác), `~/.vscode/extensions` (235 MB, cài lại bằng danh sách), `~/.cache`, token/auth.

## Máy mới — 3 bước

Chuẩn bị (nếu máy trắng):

```powershell
winget install --id Git.Git -e
# cài OpenCode theo hướng dẫn tại https://opencode.ai  (bản này: C:\Tools\OpenCode\opencode.exe)
```

Rồi:

```powershell
git clone https://github.com/yourue1/dotfiles C:\Tools\dotfiles
cd C:\Tools\dotfiles
.\bootstrap.ps1
```

Script sẽ copy config vào `~/.config/opencode` (file cũ được backup thành `*.bak-<timestamp>`), khôi phục `.gitconfig`, và import phiên mới nhất trong `sessions/`.

Sau đó:

```powershell
opencode auth login          # export KHÔNG mang theo key, phải đăng nhập lại
opencode -s <session-id>     # mở lại đúng phiên cũ, đọc tiếp lịch sử
```

## Dán prompt này cho agent trên máy mới

> Clone `https://github.com/yourue1/dotfiles` về `C:\Tools\dotfiles`, chạy `C:\Tools\dotfiles\bootstrap.ps1` để khôi phục cấu hình OpenCode và `.gitconfig`, rồi báo lại session id mới nhất trong `C:\Tools\dotfiles\sessions\` để tôi mở tiếp bằng `opencode -s <id>`. Không commit gì thêm.

Lưu ý: agent cần `git` và quyền truy cập repo private (đăng nhập `gh` hoặc dùng PAT).

## Cập nhật ngược lại (máy đang dùng → repo)

Sau khi sửa `AGENTS.md`, thêm agent, hoặc muốn lưu phiên hiện tại:

```powershell
.\sync-out.ps1                      # export phiên đang chạy + copy config + commit + push
.\sync-out.ps1 -Message "them agent review"
```

## Ghi chú

- `sessions/*.json` là transcript đầy đủ (có nội dung file, đường dẫn máy cũ). Repo phải để **private**. Nếu buộc phải public: `opencode session export --sanitize`.
- `projectID` gắn với thư mục làm việc; khi import nên trùng đường dẫn cũ, hoặc dùng `opencode session import <file> --directory <dir>`.
- Muốn *dùng thẳng* máy cũ thay vì copy: `opencode machine add` (in join string) hoặc `opencode serve` + `--server`.
