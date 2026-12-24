/* src/common/main.c, with the NABU's quit question (Esc on the title: back
 * to the boot ROM, the Internet Adapter's menu): here, so that no string
 * has to go through zcc's -D (a shell). */
#define QUIT_ASK "BACK TO THE NABU MENU? Y/N"
#include "../common/main.c"
