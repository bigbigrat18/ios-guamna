#include "darwin.h"
void *malloc(size_t);
void *calloc(size_t, size_t);
void free(void *);
int atoi(const char *);
void exit(int) __attribute__((noreturn));
char *getenv(const char *);
