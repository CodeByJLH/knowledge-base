//
// Created by shkstart on 2023/10/8.
// 测试可变参数的函数

/*
 * 1. 为了使用可变参数，你需要引入<stdarg.h>头文件。
 * 2. 在函数中，需要声明一个va_list类型的变量来存储可变参数。它必须在操作可变参数时，首先使用。
 * 3. 使用va_start函数来初始化va_list类型的变量。它接受两个参数，参数1是可变参数对象，参数2是原始函数里面，可变参数之前的那个参数，用来为可变参数定位。
 * 4. 使用va_arg函数来逐个获取可变参数的值。每次调用后，内部指针就会指向下一个可变参数。它接受两个参数，参数1是可变参数对象，参数2是当前可变参数的类型。
 * 5. 使用va_end函数来结束可变参数的处理。
 */

#include <stdio.h>
#include <stdarg.h>

//声明一个可变参数的函数，用于计算多个整数的平均值
double average(int count,...){ //count来记录可变参数的个数
    va_list args; //args来存储可变参数
    va_start(args,count); //用来初始化va_list变量的

    // 因为这里函数类型是double
    double sum = 0.0; //记录所有整数的和

    for(int i = 0;i < count;i++){
        // va_arg函数, 每次调用后, 内部指针就会指向下一个可变参数
        int num = va_arg(args,int);  //依次取出每个可变的参数
        sum += num;
    }

    va_end(args); //结束可变参数的处理

    return sum / count;


}


int main(){
    double avg = average(5,10,20,30,40,50);
    printf("average = %.2lf",avg);

    return 0;
}
