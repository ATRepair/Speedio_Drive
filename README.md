# Speedio_Drive
Post directly from Fusion360 to a Brother Speedio C00 control as if it were a PC Drive 

*********** Use at your own risk, use Caution, Be careful, I'm not liable for your use or actions.... etc. **********

How it works:
1. The posting drive (in my setup is S:\) is really a folder on the PC. Windows' built-in subst command makes C:\SpeedioPost show up as drive S:. Fusion saves to it like any local disk.
2. The uploader is a small PowerShell script that runs hidden at sign-in. A shortcut in Windows Startup folder launches it. Once a second it checks S: for O-number files you've just saved. For each new post it:
• waits until Fusion has finished writing the file,
• sends an FTP delete for the machine's copy, because the C00 reports success when you upload over an existing program but keeps the old one,
• sends the new file with a single FTP upload (STOR), using Windows' own FTP client (.NET),
• writes SENT, FAIL, SKIP or GAVE UP to its log.
It only sends files saved in the last 10 minutes and tries at most 3 times. That's what keeps several PCs from fighting over the machine.
3. The view drive (in my setup is M:\) is a read-only FTP mount. rclone connects to the control over FTP. A Windows File System Proxy makes that connection look like a drive letter. It's read-only on purpose, because the C00's FTP server refuses the renames and temporary file names that a normal read-write mapped drive needs.
4. The login is saved once per PC. The FTP user and password are stored in rclone's settings file under %LOCALAPPDATA%\SpeedioDrive.
So it's the same FTP that BrotherComm uses, with a local folder in front so Fusion never touches the machine directly. BrotherComm's own Ethernet transfer uses a different method, a Brother-specific protocol on TCP port 10000. This kit doesn't use that.
You will assign your drive letters you want (from what is available on your PC), enter your machine IP, name, and password in the setup.

*********** Use at your own risk, use Caution, Be careful, I'm not liable for your use or actions.... etc. **********


