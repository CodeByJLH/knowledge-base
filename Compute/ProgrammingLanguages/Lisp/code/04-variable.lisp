#|
变量命名规则: 
在大部分编程语言(如 C, Java, Python)中，变量名通常只能包含字母(不区分大小写)、数字和下划线
但在 Lisp 中, 允许特殊字符: +, -, *, /, @, $, %, ^, &, _, =, <, >, ? 等
禁止字符: 
空格(因为空格用于分隔表达式)
括号 ()(因为括号用于界定表达式边界)
分号 ;(因为它是注释的开始)
引号 "(用于字符串)。反斜杠 \ 和竖线 |(用于转义)
|#

#|
命名风格: 
Kebab-case (串式命名), 一般使用小写字母
与 Python 的 snake_case 或 Java 的 camelCase 不同，Lisp 社区的标准是使用连字符(减号)
推荐: calculate-final-score
不推荐: calculateFinalScore 或 calculate_final_score

使用 defvar 或 defparameter 定义的全局变量, 必须在首尾添加星号 *, 例如: *variable-name*
使用 defconstant 定义, 首尾使用加号 +, 例如: +constant-name+
内部变量与底层函数, 以百分号 % 开头, 例如: %name
|#

;; 局部变量
(let ((x 10)
      (y 20))
      (format t "10 * 20 = ~d~%" (* x y))
    ); 在这个括号范围内，x 是 10, y 是 20, 一旦出了括号，x 和 y 就不存在了

(let* ((a 5)
       (b (* a 2))); 这里可以用 a, 允许后面的变量引用前面的变量
       (format t "b = ~d~%" b)
    )

;; 全局变量, defvar 是 define variable(定义变量)的缩写，用于在全局(顶层)定义一个特殊变量(动态作用域变量)
;; 可以只定义不赋值
;; 全局变量名带两个星号不是强制的, 是默认规范, 这样一眼就知道这个变量作用域是全局的
;; 如果定义的变量已经赋值过了, 第二次定义赋值无效, 但可以修改
(defvar *limit* 100 "可以加注释")   ; 第一次，*limit* 设为 100
(defvar *limit* 999)   ; 第二次，*limit* 仍然是 100(没有变成 999)
(format t "limit = ~d~%" *limit*)
;; 修改变量, setf 或 setq. setf 更通用, 可以给各种位置赋值: setq 专用于变量
(setf *limit* 200)   ; 现在 *limit* 变成 200
(format t "修改后的limit = ~d~%" *limit*)

;; 与 defvar 的“只初始化一次”不同，defparameter 每次执行(无论是首次加载、重新加载，还是直接在 REPL 中再次输入)
;; 必须有初始值
;; 如果变量不存在，创建它并赋予初始值
;; 如果变量已存在，丢弃旧值，重新赋值为新的初始值
(defparameter *level* 3 "变量描述, 可选, 非强制")
(defparameter *level* 4 "变量描述, 可选, 非强制")
(format t "defparameter定义变量可以重置 = ~d~%" *level*)
(setf *level* 5)    ; 通用的赋值工具(可以给列表元素、数组、结构体等赋值)
(format t "defparameter定义变量也可以修改 = ~d~%" *level*)

;; setq 在 Common Lisp 规范中，setq 主要是用来修改变量的
;; 如果你没定义就 setq, 编译器不确定你是想创建一个全局变量, 还是不小心拼错了某个局部变量名
;; setq 是 Lisp（Common Lisp 和 Emacs Lisp）中最核心的赋值操作符, 它的基本概念是"赋值"
;; (setq symbol1 value1 [symbol2 value2 ...])
(defvar q nil)
(defvar w nil)
(defvar e nil)
(setq q 5
      w 10
      e (+ q w)) ; 此时 q=5, w=10, e=15
(format t "e = ~d~%" e)
