# KeyPort release notes

## 0.29.1 (versionCode 726)

Built as APK 47420286724, gate 47420379017.

Storage. KeyPort opens projects through Android's system folder picker, so by default it only touches the folder you pick, and its own settings and session files stay in its private app storage. If you also grant all-files access (Android Settings, Special app access, All files access, KeyPort), KeyPort can read and write across shared storage, not just the selected project folder: all of internal shared storage, an SD card and a USB drive, including Android/media. Two limits stay. It still cannot open other apps' private Android/data folders, and Android blocks writes inside /sdcard/Android. Decline the grant and nothing breaks: KeyPort keeps working in the folder you picked.
