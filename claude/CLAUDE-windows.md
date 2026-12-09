
## WSL
- Translate Windows paths I give (`C:\Users\...\file.png`) to `/mnt/c/Users/.../file.png` and read them directly
- Shell scripts use LF line endings. On `\r` errors or odd parse failures, check for CRLF first (Windows editors, `core.autocrlf=true`) and fix with `sed -i 's/\r$//'`
