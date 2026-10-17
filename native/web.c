// SPDX-License-Identifier: CC0-1.0
#include <stdlib.h>
void *fxe_web_alloc(size_t size) { return malloc(size ? size : 1); }
void fxe_web_free(void *pointer) { free(pointer); }
