//
// Created by poiu on 2024/3/7.
//

#include <stdio.h>
#include <stdlib.h>

void show() {
    printf("2222\n");

    // 退出整个程序, 不止是退出这个函数
    exit(EXIT_SUCCESS);
    printf("3333");
}

int main() {
    printf("1111\n");
    show();

    // 因为 show 函数里已经退出程序了, 所以后面的语句也不会执行了
    printf("44444");

    return 0;
}