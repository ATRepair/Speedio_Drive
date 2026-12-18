BROTHER SPEEDIO (CNC-C00) POSTING DRIVE FOR FUSION 360
Free, works on any Windows 10/11 PC, one machine or many
=====================================================================

Tested on a Speedio S700X1 with a CNC-C00 control. Other Brother
controls with FTP may work but haven't been tested. Use at your own
risk, and keep backups of your programs.
=====================================================================

WHAT IT DOES
------------
For each machine you set up, the PC gets two drives in File Explorer.
You choose the letters. The usual setup for one machine is:

  S:  POSTING DRIVE. Set it as Fusion 360's post output folder.
      Anything saved here gets sent to the machine within a few
      seconds, and replaces the program with the same number.

  M:  MACHINE VIEW (read-only, optional). Shows what's in the
      machine's memory right now. Use it to check posts or copy
      programs off.

A second machine gets its own pair, for example T: and N:, and a
third U: and O:. Each machine has its own posting folder, login and
log, so they never interfere.

It uses the FTP server built into the CNC-C00 control, plus free
open-source tools: rclone (MIT license), WinFsp (GPLv3 with a FLOSS
exception, free to use), and Windows' built-in "subst" command.
There are no licenses to buy.

Why not just map the machine's FTP as a normal drive? The C00 FTP
server refuses renames and temporary file names. Fusion renames the
old program to .bak before writing the new one, so a normal FTP
drive mapping leaves you with .bak files and failed uploads. Here,
Fusion writes to a local folder, and the uploader sends each
finished file to the machine in a single step.


WHAT YOU NEED
-------------
1. Each machine's FTP server turned on and the machine on your
   network. On the control, open the Ethernet/FTP communication
   parameter screen (see the Operation Manual, "Communication"
   chapter) and write down:
     - the machine's IP address
     - the FTP user name and password, if one is set
   If you already use another FTP tool or drive-mapper with the
   machine, copy the IP, user and password from its settings.
2. A Windows PC on the same network as the machines.
3. About 3 minutes per PC.


INSTALL (each PC)
-----------------
1. Extract this zip to a folder, for example C:\speedio-drive
   (right-click the zip > Extract All).
2. If another program on the PC already uses the drive letters you
   want, disconnect it or pick different letters in step 4.
3. Double-click Install.bat. Do NOT use "Run as administrator",
   or the drives won't show for your user.
4. Answer the questions for the first machine:
     Machine name           press Enter for Speedio (letters/digits)
     Machine IP address     e.g. 192.168.1.50
     FTP user name          leave blank if the machine has none
     Posting drive letter   press Enter for S
     View drive letter      press Enter for M, or type NONE
     Re-enter password?     press Enter (N) the first time
5. If Windows asks to install WinFsp, click Yes. It's needed once,
   for the view drives.
6. Type the FTP password when asked. Nothing shows on screen while
   you type, which is normal.
7. Look for the green "Done."
8. It asks "Set up another machine on this PC?". Type Y to add the
   next machine. Give it a different name (e.g. Speedio2) and
   different letters (e.g. T and N). Type N when you're finished.

The drives come back on their own every time you sign in. Run
Install.bat again any time to add a machine or change one. Using
the same machine name again changes that machine's settings.

If you'd rather type it yourself, open Windows PowerShell normally
and run this once per machine:
  cd <the folder that contains Install.bat>
  powershell -ExecutionPolicy Bypass -File .\Install-SpeedioDrive.ps1 -Name Speedio -MachineIP <IP> -User <user> -DriveLetter S -BrowseLetter M
For more machines, change -Name and the letters (-BrowseLetter ""
for no view drive). Add -Reconfigure to re-enter IP/user/password.


SET UP FUSION 360
-----------------
- In the Post Process dialog, set Output folder to the posting drive
  of the machine you're posting to, for example S:\ 
- Give programs numbers O0001 to O8999, so files are named like
  O1001.NC. The C00 keeps programs in its root folder under these
  names, and other names are ignored by the uploader.


CHECK IT WORKS
--------------
1. Post a program to the posting drive from Fusion.
2. Wait about 5 seconds and open the view drive (e.g. M:\). The
   program should show the current date and time.
3. Open it at the control to confirm it's the program you posted.
If it isn't there, open that machine's log by pasting the path into
File Explorer's address bar (use the machine name you chose):
  %LOCALAPPDATA%\SpeedioDrive\uploader-Speedio.log
Each upload writes one line: SENT, FAIL, SKIP or GAVE UP with the
reason.


UNDO / REMOVE (each PC)
-----------------------
1. Double-click Uninstall.bat. It lists the machines set up on this
   PC. Type the name of one to remove, or ALL.
2. That machine's drives are removed and nothing starts for it at
   sign-in anymore. When the last machine is removed, the saved
   logins and rclone are deleted from the PC too.
3. Optional:
     - Delete the posting folders (C:\SpeedioPost, and
       C:\SpeedioPost-<name> for other machines). They hold local
       copies of posted programs.
     - Delete the folder you extracted this zip to.
     - Remove WinFsp in Settings > Apps > Installed apps, unless
       another program uses it.
4. Point Fusion's output folder somewhere else.
Removing never deletes anything on the machines.


GOOD TO KNOW
------------
- Deleting a file from a posting drive does NOT delete it from the
  machine. Delete programs at the control.
- View drives are read-only. You can copy from them, but never save
  to them.
- Posting the same program number again replaces it on the machine.
- SEVERAL PCS ARE SAFE. Each PC sends only a program you posted in
  the last 10 minutes, and tries at most 3 times. An old file on
  another PC is never pushed over the machine. Skipped or failed
  files show SKIP or GAVE UP in the log; post again from Fusion to
  send. The control's Communication monitor shows which PC (IP
  address) each upload came from.
- IF A MACHINE IS OFF WHEN YOU POST, the posting drive still saves
  normally. The uploader tries 3 times (about 40 s), logs GAVE UP
  and stops. It never sends the file later on its own; post again
  once the machine is on. The view drive appears once the machine
  is reachable (checked every 30 seconds).
- The password is saved on each PC under
  %LOCALAPPDATA%\SpeedioDrive\rclone.conf. It's obscured, not
  encrypted, so treat that PC account as trusted.


TROUBLESHOOTING
---------------
"Can't reach <IP> port 21"
    Setup still finishes. Check the network cable, the IP, and that
    FTP is on at the control. If the IP was typed wrong, run
    Install.bat again with the same machine name and answer Y to
    re-enter the settings.
"The machine answered but the FTP login or listing failed"
    Wrong user or password. Run Install.bat again with the same
    machine name and answer Y to re-enter the password.
"Drive X: is already in use" / "already used by machine ..."
    Another drive or another machine uses that letter. Pick another
    letter, or disconnect the other drive.
FAIL lines in the log with 550
    The control refused the file. Check the name is O####.NC and the
    program isn't open or running on the control.

Tested on a Speedio S700X1 with a CNC-C00 control. Other Brother
controls with FTP may work but haven't been tested. Use at your own
risk, and keep backups of your programs.

You are welcome to use this software freely for your personal or business purposes. However, sharing, copying for others, reselling, or redistributing this software in any form without prior written authorization is strictly prohibited.
