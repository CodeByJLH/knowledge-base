//
// Created by poiu on 2024/2/22.
//

#include <stdio.h>

int main() {
    // 情况1: 隐式转换, 窄类型自动转为宽类型
    short s1 = 2;
    int i1 = s1;
    long l1 = i1;
    double d1 = 123.4;
    float f1 = 123.4f;

    char c1 = 'A';
    // short 和 char 类型宽度相同, 运算会转为int类型, 编译器会报错
    // short s2 = s1 + c1;
    // 所以short 和 char 类型应该用int类型
    int s2 = s1 + c1;
    printf("%d", s2);



    // 情况2: 宽类型赋值给窄类型
    // float f1 = 123.4; // 123.4默认是double类型, 转为 float 类型会报错

    //为了避免上述的警告，我们需要使用强制类型转换
    //规则2：强制类型转换：显式的将宽类型转换为窄类型。需要使用强转符：()

    double dd1 = 12.9;
    int ii1 = (int)dd1; //没有警告
    printf("ii1 = %d\n",ii1); //数据截断

    //注意：强制类型转换会导致精度损失。

    int i = 40000;
    short s = (short)i;
    printf("%d\n",s); //-25536

    return 0;
}