# 背单词 VocabApp

完全免费的 iOS 背单词 App（iPhone / iPad 通用），自己签名安装，不上架 App Store。

## 功能
- 内置词库：中考核心（1601 词）、高考核心（3674 词）、考研核心（4801 词）、星火英语·四级（3846 词）、六级核心（5406 词）、雅思核心（5040 词）、托福核心（6974 词），含音标、中文释义、英文例句（约六成词有，来自 Princeton WordNet）和词根词缀拆解，词库数据来自开源词典 ECDICT
- 自建词库：粘贴单词表即可创建（每行一个：`单词 释义` 或 `单词,释义` 或只有单词）
- 艾宾浩斯复习排期：认识后按 1、2、4、7、15、30 天复习；模糊 4 小时后；不认识 10 分钟后并在本组重复
- 深色风格 + 液态玻璃界面（iOS 26 系统 Liquid Glass，带折射高光；旧系统自动回退毛玻璃，编译需 Xcode 26，GitHub Actions 已切 macos-26 runner）；学习卡片左右滑动操作：右滑认识、左滑不认识、下滑模糊
- 拼写模式、切词自动发音（可自动拼读字母）、例句朗读、生词本（星标收藏）、每日新词目标、学习统计
- 进度和自建词库保存在设备本地，无账号、无广告、无内购

## 得到 IPA 的两种方法

### 方法一：GitHub Actions 云端编译（不用装 Xcode）
1. 在 GitHub 新建一个仓库，把本文件夹全部内容上传（注意 `.github` 文件夹也要传）。
2. 打开仓库的 Actions 页，运行 "Build unsigned IPA"（push 到 main 也会自动跑）。
3. 跑完后在 Artifacts 里下载 `VocabApp-unsigned-ipa`，解压得到 `VocabApp-unsigned.ipa`。
4. 把 IPA 传到 iPhone/iPad，用 SideStore 打开安装，用自己的 Apple ID 签名。
   免费签名 7 天有效，SideStore 开着自动刷新即可续签（需 LocalDevVPN 保持连接）。

### 方法二：自己 Mac 上 Xcode 编译
1. Mac 装 Xcode，打开 `VocabApp.xcodeproj`。
2. Signing & Capabilities 里选自己的 Apple ID 团队（免费账号即可），Bundle Identifier 如冲突改成自己的。
3. iPhone/iPad 连 Mac，选设备后点运行，即可装到设备上（同样 7 天有效，重新运行可续）。
4. 想要 IPA 文件：Product → Archive 后导出，或用方法一。

## 说明
- 系统要求 iOS 16 及以上。
- 考研词库为考研大纲核心 4801 词；市面“考研 8000 词”是大纲词加扩展词的合集，可把扩展词表粘贴进自建词库补充。
