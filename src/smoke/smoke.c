/* 32-bit PE stand-in for the Proton smoke test.
 * Prints the machine type, writes a marker file, and exits 42.
 * This is not a game and it does not link any game library.
 */
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv) {
    const char *marker = NULL;
    FILE *out;
    int i;

    printf("machine: I386\n");
    fflush(stdout);

    for (i = 1; i < argc; i++) {
        if (strncmp(argv[i], "--marker=", 9) == 0) {
            marker = argv[i] + 9;
        }
    }
    if (marker == NULL || marker[0] == '\0') {
        fprintf(stderr, "smoke: missing --marker=\n");
        return 2;
    }

    out = fopen(marker, "wb");
    if (out == NULL) {
        fprintf(stderr, "smoke: cannot write marker\n");
        return 3;
    }
    if (fprintf(out, "machine: I386\nexit: 42\n") < 0) {
        fclose(out);
        return 3;
    }
    if (fclose(out) != 0) {
        return 3;
    }
    return 42;
}
