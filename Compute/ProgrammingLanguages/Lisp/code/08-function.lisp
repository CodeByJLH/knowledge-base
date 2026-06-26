;; 基本函数的语法, Lisp 不需要写 return 关键字, 函数体中最后一个表达式的结果就是返回值
(defun average (x y)
  "计算 X 和 Y 的算术平均值, 可以写入函数解释文档"
  (/ (+ x y) 2.0))

(format t "~a~%" (average 4 9))

;; 可选参数 (&optional), 如果没有传入, 则使用默认值（默认为 nil）
(defun greet (name &optional (greeting "Hello"))
  (format t "~a, ~a!~%" greeting name))

(greet "")
(greet "Tom")           ; 输出: Hello, Tom!
(greet "Tom" "Welcome") ; 输出: Welcome, Tom!

;; 剩余参数 (&rest), 将所有剩余的参数收集到一个列表中
;; 接收所有参数存入列表 numbers
;; 使用 reduce 遍历这个列表，反复调用 + 函数, 相当于执行了: (+ (+ 1 2) 3)
(defun sum-all (&rest numbers)
  (reduce #'+ numbers)) ; 

(format t "1 + 2 + 3 + 4 + 5 = ~d" (sum-all 1 2 3 4 5))

;; 什么时候需要reduce, 只有当你觉得原生的 + 不够用时。例如, 你想定义一个只加正数的求和函数
(defun sum-only-positive (&rest numbers)
  "接收任意数量的参数, 过滤掉负数和零，最后求和。"
  ;; 1. &rest numbers: 把传入的所有参数（如 10, -5, 20）收集成一个列表: (10 -5 20)
  (reduce #'+ 
          ;; 2. (remove-if-not #'plusp numbers):
          ;;    - plusp 是一个判断函数，数字 > 0 返回真(t)
          ;;    - #'plusp 表示引用这个函数本身
          ;;    - remove-if-not 会遍历 numbers 列表，留下符合条件的
          ;;    - 这里执行完后，列表变为 (10 20)
          (remove-if-not #'plusp numbers)))

;; 调用测试
(print (sum-only-positive 10 -5 20)) ; 现在加上 print，你会看到输出 30

;; flet(Function Let)用于在局部范围内定义函数, 它非常类似于用来定义局部变量的 let, 只不过它绑定的是函数名
;; 定义的函数不能调用它自己(不能递归), 也不能调用同一个 flet 块中定义的其他函数
(defun test-local-scope ()
  (flet ((double (n)
           (* n 2)))
    (format t "内部调用: (double 10) = ~a~%" (double 10))) ; 正常工作
  
  ;; 尝试在 flet 外部调用 double
  ;; 这里会报错，因为 double 已经在围墙外“消失”了
  ;; (format t "外部尝试调用: ~a" (double 20))
) 
;; 执行函数
(test-local-scope)

;; lambda 是一个"匿名函数", 也就是一个没有名字的函数
;; ( (lambda (参数) 逻辑) 实际的值 )
(format t "计算结果: ~A~%" ((lambda (x) (* x x)) 5)) ; 输出: 25

;; mapcar 的作用是把函数应用到列表的每个元素上
;; 这里我们临时写一个 lambda, 给每个数字加 10
;; 有些Lisp方言里lambda有可能会省略, 在正式的 Common Lisp 语法书里, lambda 就是那个不可或缺的
(format t "批量加10: ~A~%" 
        (mapcar (lambda (x) (+ x 10)) '(1 2 3))) ; 输出: (11 12 13)

;; 习惯用法：在 lambda 前面加上 #'
;; 当你把一个函数(无论是匿名的还是有名的)传给另一个函数时, 你会经常看到 #' 这个符号, 它叫 Function Quote。
;; 作用: 告诉 Lisp, "后面这个东西是一个函数, 请按函数规则处理它", 而不是把它当成一个普通变量。
(format t "批量乘2: ~A~%"
        (mapcar #'(lambda (x) (* x 2)) '(10 20 30)))