;; 常量是在程序运行期间值不应改变的全局符号。在 Common Lisp 中，使用 defconstant 定义常量
;; 命名约定: 常量通常用 +name+（加号包围），例如 +pi+、+max-buffer-size+。这并非语法强制，但社区广泛遵循。
;; 初始值: 必需, 且必须是字面量或可在编译时求值的表达式（因为编译器会内联常量值）。
;; 常量描述文档: 可选

(defconstant +pi+ 3.1415926535 "圆周率常量 π")
;; (setf +pi+ 3.14)   ; 错误, 后果未定义
(format t "自定义的圆周率 = ~f~%" +pi+)

;; 多次定义必须值一致：如果重新定义同一个常量，新值必须与旧值相等（eql），否则行为未定义
(defconstant +version+ 1)   ; 定义
;; (defconstant +version+ 2)   ; 危险！值不一致，后果未定义


;; 内置常量: Common Lisp 将一些重要的常数值内置于语言中
;; T, 符号, 逻辑"真"值
;; NIL, 符号/列表, 逻辑“假”值, 同时也代表空列表 ()
;; PI, LONG-FLOAT, 最精确的长浮点数 π 近似值
(format t "内置常量PI = ~f~%" pi)


;; 系统实现相关参数, 这些常量的值取决于具体的Lisp实现（如SBCL, Clozure CL等），通常定义在 COMMON-LISP 包中
(format t "当前实现能表示的最大定长整数 = ~d~%" MOST-POSITIVE-FIXNUM)
(format t "当前实现能表示的最小(即最负的) = ~d~%" MOST-NEGATIVE-FIXNUM)
(format t "当前实现能表示的最大长浮点数 = ~d~%" MOST-POSITIVE-LONG-FLOAT)
(format t "当前实现能表示的大于0的最小长浮点数(正下溢阈值) = ~d~%" LEAST-POSITIVE-LONG-FLOAT)
(format t "长浮点数的相对精度，即满足(/= 1.0L0 (+ 1.0L0 eps)) 的最小正数 = ~d~%" LONG-FLOAT-EPSILON)