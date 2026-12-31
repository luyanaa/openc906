dir /bin 0755 0 0
dir /dev 0755 0 0
nod /dev/console 0600 0 0 c 5 1
nod /dev/tty 0666 0 0 c 5 0
nod /dev/null 0666 0 0 c 1 3
file /init rootfs_v/init 0755 0 0
file /bin/busybox rootfs_v/bin/busybox 0755 0 0
file /bin/fptest_scalar rootfs_v/bin/fptest_scalar 0755 0 0
file /bin/glibc_prog rootfs_v/bin/glibc_prog 0755 0 0
file /bin/musl_prog rootfs_v/bin/musl_prog 0755 0 0
file /bin/rvvtests rootfs_v/bin/rvvtests 0755 0 0
file /bin/llvmautovec rootfs_v/bin/llvmautovec 0755 0 0
slink /bin/sh busybox 0777 0 0
slink /bin/mount busybox 0777 0 0
slink /bin/cat busybox 0777 0 0
slink /bin/echo busybox 0777 0 0
slink /bin/ls busybox 0777 0 0
slink /bin/uname busybox 0777 0 0
slink /bin/printf busybox 0777 0 0
slink /bin/sleep busybox 0777 0 0
slink /bin/true busybox 0777 0 0
slink /bin/false busybox 0777 0 0
slink /bin/expr busybox 0777 0 0
slink /bin/grep busybox 0777 0 0
slink /bin/head busybox 0777 0 0
slink /bin/tail busybox 0777 0 0
slink /bin/chmod busybox 0777 0 0
slink /bin/mkdir busybox 0777 0 0
slink /bin/rm busybox 0777 0 0
slink /bin/pwd busybox 0777 0 0
slink /bin/umount busybox 0777 0 0
slink /bin/dmesg busybox 0777 0 0
slink /bin/poweroff busybox 0777 0 0
slink /bin/reboot busybox 0777 0 0
slink /bin/test busybox 0777 0 0
slink /bin/[ busybox 0777 0 0
