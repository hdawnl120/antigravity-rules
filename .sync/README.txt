Antigravity Global Rules Real-Time Git Sync
===========================================

目录说明（刻意不使用 .md 后缀，避免被 Antigravity 误当成全局规则加载）：
- sync.ps1 / sync.sh         : 单次双向同步（自动 commit -> pull --rebase -> push）
- watch-windows.ps1          : Windows 后台文件监听（保存后 3 秒推送）+ 每 60 秒自动拉取
- install-windows.ps1        : Windows 注册开机/登录自启计划任务并立即启动
- watch-linux.sh             : Linux 后台文件监听（inotifywait 或轮询降级）+ 每 60 秒自动拉取
- setup-linux.sh             : Linux 一键配置 systemd --user 后台实时同步服务（不可用时自动降级为 cron）

Linux 新电脑一键部署步骤：
1. 确保已安装 git 并完成 GitHub 认证（SSH 密钥或 gh auth login / credential helper）：
   git config --global user.name "你的名字"
   git config --global user.email "你的邮箱"
2. 将本仓库克隆到 Antigravity 全局规则目录：
   mkdir -p ~/.gemini/config
   git clone <你的GitHub私有仓库地址> ~/.gemini/config/rules
3. 启动后台实时同步服务：
   bash ~/.gemini/config/rules/.sync/setup-linux.sh

日志与排错：
- 同步日志位于 .sync/sync.log
- Windows 查看任务：Get-ScheduledTask -TaskName AntigravityRulesRealTimeSync
- Linux 查看服务：systemctl --user status antigravity-rules-sync.service
