#include "darwin.h"
int usleep(useconds_t);
unsigned int sleep(unsigned int);
int close(int);
ssize_t write(int, const void *, size_t);
int execv(const char *, char *const[]);
