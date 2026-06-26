;; format: 格式化输出函数
;; t: 代表目的地, 即你的屏幕
;; ~%: 在 Lisp 的 format 函数中代表换行
(format t "Hello, Lisp World!~%")


;;; Lisp 的运行模式
;;; 与 Python(通常是解释/字节码)或 C (完全提前编译)不同, Lisp 走的是一条“混合”道路：
;;; - 解释执行: 当你在 REPL（交互式环境）中输入一行代码时, 解释器可以直接读取并运行它。这非常适合快速调试。
;;; - 增量编译(Incremental Compilation): 这是 Lisp 的大招。你可以在程序运行的过程中，只编译某一个函数。这意味着你不需要重启程序，就能把某个函数的运行速度提升到接近 C 语言的水准。
;;; - 提前编译(AOT): 你也可以像 C 语言那样，把整个 .lisp 文件编译成二进制格式

;; 编译命令: sbcl --non-interactive --eval '(compile-file "01-helloworld.lisp")' --quit
;; .fasl 文件虽然是编译后的二进制格式，但它并不是一个独立的操作系统可执行文件
;; 你可以把它类比为 Python 的 .pyc 文件或者 Java 的 .class 文件。它们包含了机器码, 但需要一个“宿主”（也就是 Lisp 运行时）来解释如何执行这些机器码
;; 运行 .fasl 文件: sbcl --noinform --load 01-helloworld.fasl --quit
;; - --noinform: 不打印 SBCL 的版本和版权信息