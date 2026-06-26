//
// Created by poiu on 2024/2/22.
//

#include <stdio.h>

int main() {
    /*
     * 1. scanf()的使用
     * 格式：scanf("格式控制字符串",参数地址列表)
     */

    // 练习: 计算圆的面积, 其半径由用户指定
//    double radius;
//    printf("输入圆的半径:");
//    // 在printf语句之后scanf语句之前加入刷新缓冲的代码 fflush(stdout);
//    fflush(stdout);
//    scanf("%lf", &radius);
//    double area = 3.1415926 * radius * radius;
//    printf("圆的面积=%lf\n", area);

    //练习: 输入多个变量的值，求乘积
    int a,b,c;//用于接收从键盘输入的三个值

//    printf("enter three numbers:");
////    scanf("%d%d%d",&a,&b,&C); //输入数据时，使用空格、Tab、回车操作分隔
//    fflush(stdout);
//    scanf("%d,%d,%d",&a,&b,&C); //输入数据时，使用逗号分隔
//
//    int result = a * b * C;
//    printf("result = %d\n",result);


    /*
    * 3. getchar()与putchar()的使用
    *   > putChar():输出一个字符
    *   > getChar():输入一个字符
    * */
//    char c1 = 'A';
//    putchar(c1);
//
//    fflush(stdout);
//    char c2 = getchar(); //是一个阻塞式的函数
//    putchar(c2);


    /*
     * 4. gets()与puts()的使用
     *   > puts() : 输出一个字符串
     *   > gets() : 输入一个字符串
     * */

    //超纲：
    //输出字符串
    char str[] = {"China"};
    puts(str);
    char str1[] = {"Beijing"};
    puts(str1);

    //读入字符串
    char str2[15];
    printf("enter your name:");
    fflush(stdout);
    gets(str2);  //从键盘读入字符串，并将字符串数据保存在str2数组中

    puts(str2);

    return 0;
}