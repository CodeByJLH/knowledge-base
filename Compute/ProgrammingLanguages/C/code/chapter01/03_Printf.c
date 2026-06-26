//
// Created by poiu on 2024/1/23.
//

// 常用占位符
/* %C : char型数据
 * %d : 十进制整数(int)
 * %f : 浮点数(float)
 * %ld : 十进制整数(long)
 * %lf : 十进制浮点数(double)
 * %p : 指针
 * %s : 字符串
 * %u : 十进制无符号整数(unsigned int)
 * */

#include <stdio.h>

int main(){
    int id = 123;
    printf("Tom score is %d, level is %C\n", id,'A');

    // 1. 限定长度
    printf("This is %5d\n",id);
    /* 说明：%5d 表示这个占位符的宽度至少为5位。如果不满5位，对应的值的前面会添加空格。
     * 输出的值默认是右对齐, 即输出内容前面会有空格; 如果希望改成左对齐,
     * 在输出内容后面添加空格, 可以在占位符的 % 的后面插入一个 - 号。
     * */
    printf("This is %-5d\n", id);

    // 2. 显示正负号, 在占位符的 % 的后面插入一个 + 号, 负数可写可不写。
    printf("This is %+d\n", +10);
    printf("This is %d\n", -10);

    // 3. 限制小数位, float类型默认保留6位小数, 最后一位小数还会四舍五入。
    float f = 3.1415926535f;
    double d = 3.1415926535;
    printf("This is %f\n", f);
    // %.8f 表示保留8位, float小数位前5位是准确的, 后面数字不准, 取决于变量类型, 而不是占位符类型。
    printf("This is %.8f\n", f);
    // %.8lf 表示保留8位, double是准确的, 取决于变量类型, 而不是占位符类型。
    printf("This is %.8lf\n", d);
    // 这种写法可以与限定宽度占位符, 结合使用。
    printf("This is %8.2f\n", f);

    return 0;
}