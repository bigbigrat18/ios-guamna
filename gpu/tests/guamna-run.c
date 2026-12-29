/*
 * guamna-run: run at boot in place of the first launch of one daemon (kernel: guamna_exec_redirect,
 * boot-arg guamnarun, default /usr/libexec/lockdownd, which runs as root). Then it becomes the
 * daemon it stood in for (same pid, same arguments), so launchd sees nothing unusual. On the way:
 *   - jailbreak first boot: if the root has the Procursus bootstrap's /var/jb/prep_bootstrap.sh
 *     (tools/guamna-jailbreak.sh, iosroot.yml), run it (no password prompt), then give mobile and
 *     root the password "alpine". The script deletes itself, so this happens once.
 *   - boot-arg guamnagltest=1: wait for the kernel's GPU service and run /guamna/bin/gl_test.
 *   - boot-arg sweetusb=4: make sure the USB network interface en2 has a DHCP service (guamna-net.h).
 *   - every boot: load the bootstrap's launch daemons (/var/jb/Library/LaunchDaemons: sshd ...), which
 *     launchd does not know of (a rootless jailbreak loads them itself), in the background after 30 s.
 */
#include <IOKit/IOKitLib.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <sys/wait.h>
#include <unistd.h>
#include "guamna-net.h"

static void
victim(char *out, size_t room)
{
	char args[1024];
	size_t len = sizeof(args);

	strlcpy(out, "/usr/libexec/lockdownd", room);
	if (sysctlbyname("kern.bootargs", args, &len, NULL, 0) == 0) {
		args[sizeof(args) - 1] = 0;
		char *p = strstr(args, "guamnarun=");
		if (p != NULL && p[10] == '/') {
			p += 10;
			size_t n = strcspn(p, " ");
			if (n < room) {
				memcpy(out, p, n);
				out[n] = 0;
			}
		}
	}
}

static bool
boot_arg(const char *word)
{
	char args[1024];
	size_t len = sizeof(args);

	if (sysctlbyname("kern.bootargs", args, &len, NULL, 0) != 0) {
		return false;
	}
	args[sizeof(args) - 1] = 0;
	return strstr(args, word) != NULL;
}

/* sh -c SCRIPT with the bootstrap's tools first in PATH, output on the console; its exit status */
static int
shell(int console, const char *script)
{
	static char *const env[] = { "PATH=/var/jb/usr/local/sbin:/var/jb/usr/local/bin:/var/jb/usr/sbin:/var/jb/usr/bin:"
		                     "/var/jb/sbin:/var/jb/bin:/usr/sbin:/usr/bin:/sbin:/bin",
		                     "NO_PASSWORD_PROMPT=1", "HOME=/var/root", "TERM=dumb", NULL };
	char *const argv[] = { "/var/jb/bin/sh", "-c", (char *)script, NULL };
	posix_spawn_file_actions_t fa;
	pid_t pid;
	int status = -1;

	posix_spawn_file_actions_init(&fa);
	if (console >= 0) {
		posix_spawn_file_actions_adddup2(&fa, console, 1);
		posix_spawn_file_actions_adddup2(&fa, console, 2);
	}
	int error = posix_spawn(&pid, argv[0], &fa, NULL, argv, env);
	posix_spawn_file_actions_destroy(&fa);
	if (error != 0) {
		if (console >= 0) {
			dprintf(console, "GUAMNA JB: %s: %s\n", argv[0], strerror(error));
		}
		return -1;
	}
	waitpid(pid, &status, 0);
	return status;
}

static void
jailbreak_first_boot(int console)
{
	if (access("/var/jb/prep_bootstrap.sh", F_OK) != 0) {
		return;
	}
	if (console >= 0) {
		dprintf(console, "GUAMNA JB: first boot of the bootstrap (uid %d): prep_bootstrap.sh\n", getuid());
	}
	int status = shell(console, "/var/jb/prep_bootstrap.sh");
	int pw = shell(console, "printf 'alpine\\n' | pw usermod 501 -h 0 && printf 'alpine\\n' | pw usermod 0 -h 0");
	if (console >= 0) {
		dprintf(console, "GUAMNA JB: prep status %#x, passwords %#x (mobile and root: alpine)\n", status, pw);
	}
}

int
main(int argc, char **argv)
{
	char original[256];
	int console = open("/dev/console", O_WRONLY);

	(void)argc;
	victim(original, sizeof(original));
	if (console >= 0) {
		dprintf(console, "GUAMNA RUN: standing in for %s\n", original);
	}
	jailbreak_first_boot(console);
	if (boot_arg("sweetusb=4") && console >= 0) {
		net_setup_background(console);
	}
	if (access("/var/jb/Library/LaunchDaemons", F_OK) == 0) {
		pid_t pid = fork();
		if (pid == 0) {
			if (fork() == 0) {
				int status = shell(console, "sleep 30; for p in /var/jb/Library/LaunchDaemons/*.plist; do "
				    "launchctl load -w \"$p\" 2>&1 | head -2; done; echo \"GUAMNA RUN: loaded $(ls /var/jb/Library/LaunchDaemons | wc -l) bootstrap daemons\"");
				(void)status;
				_exit(0);
			}
			_exit(0);
		}
		if (pid > 0) {
			waitpid(pid, NULL, 0);
		}
	}
	if (!boot_arg("guamnagltest=1")) {
		if (console >= 0) {
			dprintf(console, "GUAMNA RUN: now %s\n", original);
			close(console);
		}
		argv[0] = original;
		execv(original, argv);
		return 1;
	}
	/* the GPU comes up in the background during boot: wait for its service, 2 minutes at most */
	int waited = 0;
	io_service_t service = 0;
	while (waited < 240 && (service = IOServiceGetMatchingService(0, IOServiceMatching("HakiosGPU"))) == 0) {
		usleep(500000);
		waited++;
	}
	if (console >= 0) {
		dprintf(console, "GUAMNA RUN: HakiosGPU %s after %d.%d s\n", service ? "is there" : "IS NOT THERE", waited / 2,
		    waited % 2 * 5);
	}
	if (service != 0) {
		IOObjectRelease(service);
		posix_spawn_file_actions_t fa;
		/* the triangle on the panel for 8 s, then how long the GPU takes over frames of the panel's size */
		static char *const draw[] = { "/guamna/bin/gl_test", "8", "256", "256", NULL };
		static char *const fill[] = { "/guamna/bin/gl_test", "fill", "720", "1600", NULL };
		static char *const env[] = { "MESA_DEBUG=1", NULL };
		char *const *argvs[] = { draw, fill };
		const char *names[] = { "triangle", "fill 720x1600" };

		posix_spawn_file_actions_init(&fa);
		if (console >= 0) {
			posix_spawn_file_actions_adddup2(&fa, console, 1);
			posix_spawn_file_actions_adddup2(&fa, console, 2);
		}
		for (int i = 0; i < 2; i++) {
			pid_t pid;
			int status = 0;
			if (console >= 0) {
				dprintf(console, "GUAMNA RUN: gl_test, %s\n", names[i]);
			}
			int error = posix_spawn(&pid, argvs[i][0], &fa, NULL, argvs[i], env);
			if (error == 0) {
				waitpid(pid, &status, 0);
			}
			if (console >= 0) {
				dprintf(console, "GUAMNA RUN: gl_test (%s) %s, status %#x\n", names[i], error ? strerror(error) : "ran",
				    status);
			}
		}
	}
	if (console >= 0) {
		dprintf(console, "GUAMNA RUN: now %s\n", original);
		close(console);
	}
	argv[0] = original;
	execv(original, argv);
	return 1;
}
