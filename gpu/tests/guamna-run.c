/*
 * guamna-run: run at boot in place of the first launch of one daemon (kernel: guamna_exec_redirect,
 * boot-arg guamnarun, default /usr/libexec/lockdownd). Waits for the kernel's GPU service, runs
 * /guamna/bin/gl_test with its output on the console, then becomes the daemon it stood in for
 * (same pid, same arguments), so launchd sees nothing unusual.
 */
#include <IOKit/IOKitLib.h>
#include <fcntl.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <sys/wait.h>
#include <unistd.h>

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
