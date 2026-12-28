#include "darwin.h"
void *memset(void *, int, size_t);
void *memcpy(void *, const void *, size_t);
int memcmp(const void *, const void *, size_t);
size_t strlen(const char *);
int strcmp(const char *, const char *);
int strncmp(const char *, const char *, size_t);
char *strstr(const char *, const char *);
size_t strcspn(const char *, const char *);
size_t strlcpy(char *, const char *, size_t);
char *strerror(int);
