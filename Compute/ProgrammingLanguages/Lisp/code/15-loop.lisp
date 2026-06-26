;; dotimes (固定次数循环), 用于执行指定次数的操作
;; i 会增加是因为 dotimes 宏的定义中已经内置了“步进（Stepping）”操作
;; 它在每一轮循环结束时隐式地执行了 i = i + 1，直到满足终止条件

;; - 初始化:  创建一个名为 i 的局部变量, 并将其初始值设为 0
;; - 边界检查:  在每次循环开始前，检查 i 是否小于 count-form（即 5）
;; - 自动递增:  在执行完循环体（body-form）后, 自动将 i 的值加 1
;; - 终止: 当 i 等于 5 时, 停止循环
(dotimes (i 5)
  (format t "当前计数值: ~a~%" i))

;; dolist (遍历列表), 这是处理列表最常用的循环方式
(dolist (item '(apple banana cherry))
  (format t "水果: ~a~%" item))

;; 通用的 do 宏
;; do 是最正统、最灵活的循环结构, 虽然初学者可能会觉得它的语法有点绕, 它的结构如下: (do (变量定义) (终止条件与返回值) 循环体)
(do ((i 0 (1+ i)))        ; 定义 i 从 0 开始，每次循环加 1
    ((> i 5) "Done")      ; 如果 i > 5，停止循环并返回 "Done"
  (print i))              ; 循环体

;; loop 是 Common Lisp 的特色。它不使用括号嵌套语法, 而是使用类似英语的关键字。
;; 虽然它被一些纯粹派批评"不够 Lisp", 但它极其强大且高效
(loop for x from 1 to 10
      do (format t "正在处理: ~a~%" x)  ; 使用 do 来执行普通代码
      collect (* x x)) ; 使用 collect 收集结果, 在 loop 宏里，collect 是一个子句 (Clause), 它必须直接位于 loop 的顶级结构中, 而不能嵌套在其他的函数调用
      ;; 把当前循环得到的结果收集起来, 存入一个列表中, 并在循环结束时返回这个列表, 返回: (1 4 9 16 25 36 49 64 81 100)

;; block 为一段代码命名, 并允许你使用 return-from 立即从中退出并返回一个值, 这在嵌套循环或复杂逻辑中非常有用
;; block 的名字(如 my-search)具有词法作用域, 许多 Common Lisp 结构(如 defun)都会隐式地在函数体外包裹一个与函数名同名的 block
(block my-search
  (dolist (x '(1 2 3 4 5))
    (if (= x 3)
        (return-from my-search "Found three!"))) ; 立即跳出整个 block
  "Not found")

;; tagbody 允许你定义“标签”（符号或整数）, 并使用 go 指令在它们之间跳转, 这是实现状态机或模拟底层汇编逻辑的基础
;; tagbody 本身总是返回 nil, 它主要用于执行副作用(如打印、修改变量), 而不是为了获取返回值
(let ((x 0)) ; 1. 先声明并初始化变量 x
  (tagbody
     (setq x 1)
   start-tag
     (print x)
     (setq x (+ x 1))
     (if (<= x 3)
         (go start-tag)) ; 2. 跳转到标签
     (print "Done")))

;; 递归 (Recursion): Lisp 的自然循环
;; 在函数式编程思维中, 递归往往比显式的循环更受青睐, 通过"尾递归优化", 递归可以像循环一样高效, 且逻辑更优雅
(defun my-sum (lst)           ; 定义一个名为 my-sum 的函数，接收一个参数 lst
  (if (null lst)              ; 基准条件 (Base Case)：检查列表是否为空
      0                       ; 如果为空，结果自然是 0
      (+ (car lst)            ; 否则：取列表的第一个数 (Head)
         (my-sum (cdr lst))))) ; 加上“对列表剩余部分 (Tail) 再次调用自己”的结果

;; labels 类似于 flet(定义局部函数), 但 labels 定义的函数可以互相调用或自调用(递归)
(labels ((factorial (n)
           (if (= n 0)
               1
               (* n (factorial (- n 1)))))) ; 这里可以递归调用自己
  (factorial 5)) ; 输出 120