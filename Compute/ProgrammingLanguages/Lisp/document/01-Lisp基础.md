# Common Lisp 深度系统教程

> **作者前言**
>
> 本教程面向有一定编程基础、希望系统掌握 Common Lisp 的学习者。Common Lisp 是一门经过 ANSI 标准化（ANSI X3.226-1994）的多范式语言，兼具过程式、函数式与面向对象编程风格。其最大特点是**同像性（Homoiconicity）**——代码本身就是数据（S-表达式），这使得它拥有无与伦比的元编程能力。
>
> 本教程严格遵循 ANSI Common Lisp 标准，推荐使用 **SBCL**（Steel Bank Common Lisp）作为实现环境。

---

# 目录

1. [环境准备](#0-环境准备)
2. [基础：Hello World / 注释 / 输出 / 数据类型 / 布尔 / 转义字符](#1-基础)
3. [运算与变量：变量 / 常量 / 基本运算 / 数学函数](#2-运算与变量)
4. [逻辑控制：谓词 / 比较 / 判断结构](#3-逻辑控制)
5. [核心抽象：函数 / 关键字与符号 / 列表与 Cons Cell / 数组](#4-核心抽象)
6. [进阶：循环 / 结构体 / 闭包 / 宏 / 条件系统 / 文件 I/O](#5-进阶)

---

# 0. 环境准备

## 安装 SBCL

```bash
# macOS (Homebrew)
brew install sbcl

# Ubuntu / Debian
sudo apt-get install sbcl

# Windows: 从 http://www.sbcl.org/platform-table.html 下载安装包
```

## 推荐工具链

```
SBCL          ← 主实现，速度快，错误信息详尽
Quicklisp     ← 包管理器（类似 pip/npm）
Emacs + SLIME ← 最成熟的 CL 开发环境（可选：VSCode + Alive 插件）
```

## 启动 REPL

```bash
sbcl   # 进入交互式 Read-Eval-Print Loop
```

> **⚠️ 陷阱提示**：REPL 中每个表达式都会被求值并打印结果。顶层 `defun`/`defvar` 等定义形式返回的是符号名，不是函数体的返回值，初学者常对此感到困惑。

---

# 1. 基础

## 1.1 Hello World

```lisp
;;; ============================================================
;;; Hello World —— 你与 Lisp 宇宙的第一次握手
;;; ============================================================

;; PRINT 会在输出前换行，并在字符串两侧保留双引号，返回该对象本身
(print "Hello, World!")
; 输出: 
; "Hello, World!"   ← 注意有引号，这是 Lisp 的"可读"表示

;; PRINC 不打印引号，更适合面向用户的输出，返回该对象本身
(princ "Hello, World!")
; 输出: Hello, World!

;; FORMAT 是最强大的格式化输出函数（类似 C 的 printf）
;; 第一个参数 T 表示输出到标准输出 *standard-output*
;; ~% 是格式指令，表示换行（等价于 \n）
;; ~& 是"新鲜行"指令：若当前不在行首则换行，否则不换行（更智能）
(format t "Hello, World!~%")
; 输出: Hello, World!
```

## 1.2 注释

```lisp
;;; ============================================================
;;; 注释系统 —— Lisp 有四种约定俗成的注释风格
;;; ============================================================

;;; 三个分号：文件/模块级别的顶层注释，通常独占一行
;;  两个分号：代码块说明注释，与代码缩进对齐
;   一个分号：行尾注释，说明当前行的作用

;; 示例：
(defun add (a b)        ; ← 一个分号，行尾注释
  ;; 将两个数字相加    ; ← 两个分号，块注释
  (+ a b))

;;; 块注释语法（不常用，但属于 ANSI 标准）
#|
  这是一个多行块注释。
  可以跨越多行。
  #| 还可以嵌套！ |#
  这在注释掉含有分号的代码时非常有用。
|#

;; #; 是"datum comment"，注释掉紧随其后的一个完整 S-表达式
(+ 1 #;2 3)   ; ← #; 将 2 注释掉，结果为 (+ 1 3) = 4
              ; 这在调试时临时屏蔽某个参数极为方便
```

## 1.3 输出函数全景

```lisp
;;; ============================================================
;;; 输出函数 —— 细微差别决定输出格式
;;; ============================================================

;; WRITE：最底层，输出可被 READ 函数重新读取的表示（"打印表示"）
;; 字符串带引号，特殊字符被转义
(write "hello\nworld")
; 输出: "hello\nworld"   ← 字面的反斜杠+n，不解释为换行

;; PRINT = TERPRI（换行）+ WRITE + 空格
;; 适合调试：每次输出都在新行开始，并在末尾加空格
(print 42)
; 输出:
; 42

;; PRIN1：与 WRITE 相同，但不换行、不加尾部空格
(prin1 "hello")
; 输出: "hello"   ← 带引号

;; PRINC：以"人类可读"方式输出，字符串不带引号，转义字符被解释
(princ "hello\nworld")
; 输出:
; hello
; world

;; TERPRI：仅输出一个换行符，无返回值（返回 NIL）
(terpri)

;; FRESH-LINE：若当前输出位置不在行首则换行，否则什么都不做
;; 比 TERPRI 更"礼貌"，避免产生多余空行
(fresh-line)

;;; FORMAT 格式指令速查表
;; ~a  : 类似 PRINC，人类可读格式（ASCII）
;; ~s  : 类似 PRIN1，Lisp 可读格式（S-expression）
;; ~d  : 十进制整数
;; ~f  : 浮点数
;; ~e  : 科学计数法
;; ~b  : 二进制
;; ~o  : 八进制
;; ~x  : 十六进制
;; ~%  : 换行
;; ~&  : 新鲜行（fresh-line）
;; ~t  : 制表符/列对齐
;; ~r  : 英文数词（ ~:r 为序数词）
;; ~~  : 字面波浪号
;; ~*  : 跳过参数
;; ~{  : 迭代列表，~} 结束
;; ~[  : 条件格式化，~] 结束

(format t "Name: ~a, Age: ~d, Pi: ~,4f~%" "Alice" 30 3.14159265)
; 输出: Name: Alice, Age: 30, Pi: 3.1416

;; ~,4f 表示保留 4 位小数的浮点数
;; FORMAT 的第一个参数也可以是：
;;   NIL  → 不输出，而是返回格式化后的字符串
;;   T    → 输出到 *standard-output*
;;   一个 stream 对象 → 输出到该流

(let ((result (format nil "~a + ~a = ~a" 1 2 3)))
  ;; LET 创建局部变量，RESULT 绑定 FORMAT 返回的字符串
  (print result))
; 输出: "1 + 2 = 3"
```

## 1.4 数据类型

```lisp
;;; ============================================================
;;; 数据类型 —— Common Lisp 是动态强类型语言
;;; 类型是对象的属性，不是变量的属性
;;; ============================================================

;;; ---------- 数字类型 ----------

;; 整数（INTEGER）：精度无限，不会溢出！
42          ; 十进制整数
-17         ; 负整数
#b1010      ; #b 前缀：二进制，值为 10
#o17        ; #o 前缀：八进制，值为 15
#xFF        ; #x 前缀：十六进制，值为 255
#36rZ       ; #nr 前缀：n 进制，此为 36 进制的 Z = 35

;; 有理数（RATIONAL）：精确分数，永不丢失精度
1/3         ; 三分之一，不会被近似为 0.333...
22/7        ; 分数自动化简，(/ 4 6) => 2/3
(/ 10 4)    ; => 5/2，而非 1.25

;; 浮点数（FLOAT）：有四种精度
3.14        ; 单精度 SINGLE-FLOAT（默认）
3.14d0      ; 双精度 DOUBLE-FLOAT（d 后缀）
3.14e0      ; 同单精度（e 后缀）
3.14s0      ; 短精度 SHORT-FLOAT（s 后缀）
3.14l0      ; 长精度 LONG-FLOAT（l 后缀）

;; 复数（COMPLEX）
#c(3 4)     ; #c 前缀：实部 3，虚部 4，即 3+4i

;;; ---------- 字符类型 ----------

;; 字符用 #\ 前缀表示
#\A         ; 字符 A
#\a         ; 字符 a（大小写敏感）
#\Space     ; 空格字符（不能写 #\ ）
#\Newline   ; 换行符
#\Tab       ; 制表符
#\Backspace ; 退格符
#\Return    ; 回车符
#\Null      ; 空字符（NUL）

;;; ---------- 字符串类型 ----------

;; 字符串是字符的一维数组（可变向量）
"Hello, World!"
"She said \"hello\""   ; \" 是转义的双引号（见 1.5 节）

;;; ---------- 符号类型 ----------

;; 符号（SYMBOL）是 Lisp 最独特的类型，详见第 4 章
'hello          ; ' 是 QUOTE 的缩写，防止 HELLO 被求值
'my-variable    ; 符号名默认转为大写存储

;;; ---------- 布尔类型 ----------
;; 详见 1.5 节，这里仅列出
T               ; 真（唯一的真值符号，但任何非 NIL 值都为真）
NIL             ; 假（同时也代表空列表 '()）

;;; ---------- 列表类型 ----------
'(1 2 3)        ; 引用列表，详见第 4 章

;;; ---------- 向量/数组 ----------
#(1 2 3)        ; #( ) 字面量向量，详见第 4 章

;;; ---------- 类型检查函数 ----------

(type-of 42)           ; => INTEGER
(type-of 3.14)         ; => SINGLE-FLOAT
(type-of "hello")      ; => (SIMPLE-ARRAY CHARACTER (5))
(type-of #\A)          ; => CHARACTER
(type-of 'foo)         ; => SYMBOL
(type-of '(1 2 3))     ; => CONS
(type-of T)            ; => BOOLEAN
(type-of NIL)          ; => NULL

;; TYPEP：检查对象是否属于某类型，返回 T 或 NIL
(typep 42 'integer)    ; => T
(typep 42 'number)     ; => T（INTEGER 是 NUMBER 的子类型）
(typep 42 'float)      ; => NIL

;; SUBTYPEP：检查类型层次关系
(subtypep 'integer 'number)   ; => T, T（第二个 T 表示关系确定）
(subtypep 'float 'integer)    ; => NIL, T

;; COERCE：类型转换
(coerce 42 'float)            ; => 42.0
(coerce #\A 'string)          ; => "A"
(coerce "hello" 'list)        ; => (#\h #\e #\l #\l #\o)
```

## 1.5 布尔值

```lisp
;;; ============================================================
;;; 布尔值 —— Lisp 的真/假哲学
;;; ============================================================

;; Common Lisp 的真值规则极为简洁：
;; ▶ NIL（等同于空列表 '()）是唯一的假值
;; ▶ 其他一切值均为真，包括 0、""、#\Space 等！
;;   （这与 Python/JavaScript 不同，请牢记）

;; T 是标准的"真"符号，但任何非 NIL 值都可作为真值
(if T   "yes" "no")    ; => "yes"
(if NIL "yes" "no")    ; => "no"
(if 0   "yes" "no")    ; => "yes"  ← 注意！0 是真值！
(if ""  "yes" "no")    ; => "yes"  ← 注意！空字符串是真值！
(if '() "yes" "no")    ; => "no"   ← '() 等同于 NIL，是假值

;; NOT 函数：逻辑非
(not T)       ; => NIL
(not NIL)     ; => T
(not 0)       ; => NIL  （0 是真值，所以 not 0 为假）
(not '())     ; => T    （'() 是 NIL，所以 not NIL 为真）

;; NULL 函数：专门检测 NIL（等同于 (not x)，但语义更明确）
(null NIL)    ; => T
(null '())    ; => T    （'() 即 NIL）
(null T)      ; => NIL
(null 42)     ; => NIL

;; AND：短路求值，返回第一个假值，或最后一个真值
(and T T T)         ; => T
(and T NIL T)       ; => NIL    （遇到 NIL 立即返回）
(and 1 2 3)         ; => 3      （全为真，返回最后一个值）
(and NIL (error "never reached"))  ; => NIL（短路，error 不执行）

;; OR：短路求值，返回第一个真值，或最后一个假值（NIL）
(or NIL NIL NIL)    ; => NIL
(or NIL 2 3)        ; => 2      （返回第一个真值）
(or NIL NIL)        ; => NIL

;; BOOLEAN 类型判断
(typep T   'boolean)   ; => T
(typep NIL 'boolean)   ; => T
(typep 1   'boolean)   ; => NIL  （1 不是布尔类型，虽然它是真值）
```

## 1.6 转义字符

```lisp
;;; ============================================================
;;; 转义字符 —— 字符串与字符字面量中的特殊序列
;;; ============================================================

;; 在 Common Lisp 字符串中，只有两个转义序列：
;; \"  ← 双引号本身（字符串分隔符）
;; \\  ← 反斜杠本身

"He said \"hello\""   ; => He said "hello"
"C:\\Users\\Alice"    ; => C:\Users\Alice

;; 其他"常见转义字符"在 CL 字符串中不直接支持 \n \t 等！
;; 应使用具名字符或 FORMAT 指令

;; ▶ 正确插入换行的三种方式：
;; 方式一：直接在字符串字面量中换行（源码换行即字符串换行）
"Line 1
Line 2"

;; 方式二：使用 #\Newline 字符对象
(format t "Line 1~%Line 2")     ; ~% 插入换行

;; 方式三：用 (coerce ... 'string) 构造含特殊字符的字符串
(concatenate 'string "Line 1" (string #\Newline) "Line 2")
; CONCATENATE：连接序列，第一个参数指定结果类型
; STRING #\Newline：将字符转为单字符字符串

;; 字符字面量中的具名特殊字符（#\ 前缀）
#\Newline   ; 换行 (LF, ASCII 10)
#\Return    ; 回车 (CR, ASCII 13)
#\Tab       ; 制表符 (ASCII 9)
#\Space     ; 空格 (ASCII 32)
#\Backspace ; 退格 (ASCII 8)
#\Page      ; 换页 (ASCII 12)
#\Rubout    ; 删除 (ASCII 127，即 Delete)
#\Null      ; 空字符 (ASCII 0)
#\Escape    ; Esc 键 (ASCII 27)

;; 字符与整数互转
(char-code #\A)          ; => 65    （字符 → ASCII 码）
(code-char 65)           ; => #\A   （ASCII 码 → 字符）
(char-upcase #\a)        ; => #\A
(char-downcase #\A)      ; => #\a

;; 字符比较（大小写敏感）
(char= #\a #\a)          ; => T
(char< #\a #\b)          ; => T
;; 大小写不敏感版本（加 I 后缀）
(char-equal #\a #\A)     ; => T   （CHAR-EQUAL 忽略大小写）
(char-lessp #\a #\B)     ; => T
```

---

# 2. 运算与变量

## 2.1 变量声明

> **⚠️ 重要陷阱：全局变量与词法变量**
>
> Common Lisp 有两种变量：**词法变量**（Lexical Variable，`let`/函数参数）和**动态变量**（Dynamic Variable，`defvar`/`defparameter`）。直接在顶层 `setf` 一个未声明的变量，在 SBCL 中会产生警告并创建全局动态绑定，但这是**未定义行为**，不同实现处理方式不同。永远先声明再使用！

```lisp
;;; ============================================================
;;; 变量 —— 所有声明方式的完整指南
;;; ============================================================

;;; ========== 全局动态变量（特殊变量） ==========

;; DEFVAR：定义全局动态变量
;; ▶ 若变量已有值，再次执行 DEFVAR 不会重新赋值（保护现有值）
;; ▶ 命名惯例：*earmuffs*（耳套符号，两端各一个星号）
;; ▶ 这个惯例不是语法要求，但强烈建议遵守，以区分动态变量
(defvar *my-counter* 0)          ; 声明 *my-counter*，初始值 0
(defvar *app-name* "MyApp")      ; 声明字符串全局变量
(defvar *unbound-var*)           ; 声明但不初始化（未绑定变量）

;; 第二次 DEFVAR 不会改变已有值：
(defvar *my-counter* 999)        ; *my-counter* 仍然是 0！

;; DEFPARAMETER：定义全局动态参数
;; ▶ 与 DEFVAR 的区别：每次执行都会重新赋值（适合配置参数）
;; ▶ 同样使用 *earmuffs* 命名惯例
(defparameter *max-retries* 3)
(defparameter *pi-approx* 3.14159)

;; 第二次 DEFPARAMETER 会更新值：
(defparameter *max-retries* 5)   ; *max-retries* 现在是 5

;;; ========== 词法变量（局部变量） ==========

;; LET：同时绑定多个变量，绑定之间相互独立（并行绑定）
;; 语法：(let ((var1 val1) (var2 val2) ...) body...)
(let ((x 10)          ; x 绑定为 10
      (y 20)          ; y 绑定为 20（此时 x 还不可见）
      (z "hello"))    ; z 绑定为 "hello"
  ;; 在 LET 体内，x、y、z 均为词法变量
  (format t "x=~a, y=~a, z=~a~%" x y z))
; 输出: x=10, y=20, z=hello

;; ⚠️ LET 的并行绑定陷阱：
(let ((a 1)
      (b a))          ; ← 错误！此处的 a 是外部的 a，不是上面的 1！
  b)                  ;   如果外部没有 a，会报错

;; LET*：顺序绑定，后续绑定可引用前面的变量（串行绑定）
;; 语法：(let* ((var1 val1) (var2 val2)) body...)
(let* ((a 1)
       (b (* a 2))    ; ← 合法！b 可以引用已绑定的 a
       (c (+ a b)))   ; ← 合法！c 可以引用 a 和 b
  (format t "a=~a, b=~a, c=~a~%" a b c))
; 输出: a=1, b=2, c=3

;; 单变量的 LET 简写（仍需双括号）：
(let ((result 42))
  (print result))

;;; ========== 赋值（修改变量的值） ==========

;; SETF：通用赋值宏（最常用）
;; 可以赋值给变量、列表元素、数组元素等任何"位置"
(defparameter *count* 0)
(setf *count* 10)              ; *count* 现在是 10
(setf *count* (+ *count* 1))   ; *count* 现在是 11

;; SETF 可同时赋值多个位置（从左到右执行）：
(let ((x 0) (y 0))
  (setf x 1
        y 2)           ; 依次：x←1，y←2
  (list x y))          ; => (1 2)

;; SETQ：较老的赋值形式，只能赋值给变量（不能赋值给"位置"）
;; 现代代码优先使用 SETF
(setq *count* 99)

;; INCF/DECF：原地递增/递减宏（SETF 的语法糖）
(defparameter *n* 0)
(incf *n*)       ; *n* => 1      （默认加 1）
(incf *n* 5)     ; *n* => 6      （加 5）
(decf *n* 2)     ; *n* => 4      （减 2）

;; PUSH/POP：向列表头部推入/弹出元素
(defparameter *stack* '())
(push 'a *stack*)    ; *stack* => (A)
(push 'b *stack*)    ; *stack* => (B A)
(pop *stack*)        ; => B，*stack* => (A)

;;; ========== 动态绑定（LET 与特殊变量） ==========

;; 动态变量可以在 LET 中被临时"重绑定"（不是赋值，是新的绑定层）
;; 退出 LET 后，变量自动恢复原值
(defparameter *language* "English")

(defun greet ()
  (format t "Language: ~a~%" *language*))  ; 读取动态变量

(greet)                        ; 输出: Language: English

(let ((*language* "Japanese")) ; 临时重绑定 *language*
  (greet))                     ; 输出: Language: Japanese
                               ; ← 函数体内看到了新的绑定！

(greet)                        ; 输出: Language: English（自动恢复）
;; 这是动态作用域的核心特性，也是特殊变量的命名惯例的原因
```

## 2.2 常量

```lisp
;;; ============================================================
;;; 常量 —— 不可变的命名值
;;; ============================================================

;; DEFCONSTANT：定义编译期常量
;; ▶ 值在编译时就确定，编译器可以进行内联优化
;; ▶ 命名惯例：+plus-signs+（两端各一个加号）
;; ▶ 修改已定义的常量是未定义行为（编译器可能报错）
(defconstant +max-size+ 1024)
(defconstant +app-version+ "2.0.1")
(defconstant +pi+ 3.14159265358979d0)   ; d0 后缀：双精度浮点

;; 内置常量
MOST-POSITIVE-FIXNUM    ; 平台最大固定整数（64位系统通常为 4611686018427387903）
MOST-NEGATIVE-FIXNUM    ; 平台最小固定整数
MOST-POSITIVE-SINGLE-FLOAT  ; 最大单精度浮点数
MOST-POSITIVE-DOUBLE-FLOAT  ; 最大双精度浮点数
PI                           ; 内置 π 常量（双精度）

(format t "Max fixnum: ~d~%" most-positive-fixnum)
(format t "PI = ~,15f~%" pi)
```

## 2.3 基本运算

```lisp
;;; ============================================================
;;; 基本运算 —— 前缀表达式的优雅
;;; ============================================================

;; Lisp 使用前缀（Polish）表达式：运算符在最前面
;; 好处：可以接受任意数量的参数！

;;; ========== 算术运算 ==========

;; 加法：接受任意数量参数
(+)          ; => 0    （无参数，返回加法单位元）
(+ 1)        ; => 1
(+ 1 2)      ; => 3
(+ 1 2 3 4)  ; => 10   （多参数）

;; 减法
(- 10)       ; => -10  （一元负号）
(- 10 3)     ; => 7
(- 10 3 2)   ; => 5    （相当于 10-3-2）

;; 乘法
(*)          ; => 1    （无参数，返回乘法单位元）
(* 2 3)      ; => 6
(* 2 3 4)    ; => 24

;; 除法：返回精确有理数（不丢精度！）
(/ 10 2)     ; => 5    （整除结果为整数）
(/ 10 3)     ; => 10/3  （精确有理数，不是 3.333...）
(/ 1 2 4)    ; => 1/8  （相当于 1/2/4）

;; 若要浮点除法，使用浮点数参数：
(/ 10.0 3)   ; => 3.3333333
(float (/ 10 3))  ; => 3.3333333  （强制转为浮点）

;; EXPT：幂运算（exponentiation）
(expt 2 10)       ; => 1024   （2 的 10 次方，精确整数）
(expt 2 -1)       ; => 1/2    （负指数返回有理数）
(expt 2.0 0.5)    ; => 1.4142135  （浮点幂，即平方根）

;; SQRT：平方根
(sqrt 4)          ; => 2     （精确整数输入，返回精确值）
(sqrt 2)          ; => 1.4142135  （无理数，返回浮点）
(sqrt -1)         ; => #c(0 1)    （返回复数！）

;;; ========== 整数除法 ==========

;; FLOOR：向下取整（向负无穷方向）
;; 返回两个值：商 和 余数
(floor 7 2)      ; => 3, 1   （3*2+1=7）
(floor -7 2)     ; => -4, 1  （-4*2+1=-7，向负无穷）

;; CEILING：向上取整（向正无穷方向）
(ceiling 7 2)    ; => 4, -1

;; TRUNCATE：向零取整（截断）
(truncate 7 2)   ; => 3, 1
(truncate -7 2)  ; => -3, -1  （向零，不向负无穷）

;; ROUND：四舍五入（银行家舍入：半数时取偶数）
(round 7 2)      ; => 4, -1
(round 5 2)      ; => 2, 1   （2.5 → 2，取偶数）
(round 3 2)      ; => 2, -1  （1.5 → 2，取偶数）

;; MOD：模运算（结果符号与除数相同）
(mod 10 3)       ; => 1
(mod -10 3)      ; => 2    （结果为正，与除数 3 同号）

;; REM：取余（结果符号与被除数相同）
(rem -10 3)      ; => -1   （结果为负，与被除数 -10 同号）

;;; ========== 多值接收 ==========

;; FLOOR/CEILING/TRUNCATE/ROUND 返回两个值
;; 使用 MULTIPLE-VALUE-BIND 接收多个返回值
(multiple-value-bind (quotient remainder)
    (floor 17 5)           ; 被绑定的表达式
  ;; QUOTIENT 绑定商，REMAINDER 绑定余数
  (format t "17 / 5 = ~a 余 ~a~%" quotient remainder))
; 输出: 17 / 5 = 3 余 2

;; VALUES：显式返回多个值
(defun divide (a b)
  (values (floor a b)      ; 商
          (mod a b)))      ; 余（也可以直接用 floor 的第二返回值）
```

## 2.4 数学函数

```lisp
;;; ============================================================
;;; 数学函数 —— CL 标准库的数值计算能力
;;; ============================================================

;;; ========== 三角函数 ==========
;; 参数为弧度
(sin pi)          ; => -2.4492936e-16  （近似为 0，浮点误差）
(cos 0)           ; => 1.0
(tan (/ pi 4))    ; => 1.0
(asin 1)          ; => 1.5707964  （arcsin，结果 π/2）
(acos 1)          ; => 0.0
(atan 1)          ; => 0.7853982  （arctan，结果 π/4）
(atan 1 1)        ; => 0.7853982  （两参数版：atan(y/x)，即 atan2）

;;; ========== 对数与指数 ==========
(exp 1)           ; => 2.7182817  （e^1）
(log 100 10)      ; => 2.0        （以 10 为底的对数，log₁₀(100)）
(log (exp 1))     ; => 1.0        （自然对数，ln(e)）

;;; ========== 取整函数 ==========
(abs -42)         ; => 42  （绝对值）
(max 1 2 3)       ; => 3   （最大值，可多参数）
(min 1 2 3)       ; => 1   （最小值，可多参数）
(gcd 12 8)        ; => 4   （最大公约数）
(lcm 4 6)         ; => 12  （最小公倍数）

;;; ========== 类型转换函数 ==========
(float 42)           ; => 42.0         （整数 → 单精度浮点）
(float 42 1.0d0)     ; => 42.0d0       （整数 → 双精度浮点，第二参数指定类型）
(rationalize 3.14)   ; => 7070651414971679/2251799813685248 （浮点 → 精确有理数）
(rational 0.1)       ; => 3602879701896397/36028797018963968
(numerator 2/3)      ; => 2   （分子）
(denominator 2/3)    ; => 3   （分母）

;;; ========== 随机数 ==========
(random 10)          ; => 0 到 9 之间的随机整数
(random 1.0)         ; => 0.0 到 1.0 之间的随机浮点数

;; MAKE-RANDOM-STATE：创建/复制随机数状态
(make-random-state t)          ; 基于真随机数初始化
(make-random-state *random-state*)  ; 复制当前状态（可重现随机序列）

;;; ========== 位运算 ==========
(logand #b1100 #b1010)   ; => 8   (#b1000，按位与)
(logior #b1100 #b1010)   ; => 14  (#b1110，按位或)
(logxor #b1100 #b1010)   ; => 6   (#b0110，按位异或)
(lognot #b1010)          ; => -11 （按位非，注意补码）
(ash 1 3)                ; => 8   （算术左移 3 位：1 << 3）
(ash 16 -2)              ; => 4   （算术右移 2 位：16 >> 2）
```

---

# 3. 逻辑控制

## 3.1 谓词函数

```lisp
;;; ============================================================
;;; 谓词（Predicates）—— 返回 T 或 NIL 的函数
;;; 命名惯例：通常以 P 或 -P 结尾（"predicate"的缩写）
;;; ============================================================

;;; ========== 类型谓词 ==========
(numberp 42)        ; => T   （是否为数字）
(integerp 42)       ; => T   （是否为整数）
(floatp 3.14)       ; => T   （是否为浮点数）
(rationalp 1/3)     ; => T   （是否为有理数）
(complexp #c(1 2))  ; => T   （是否为复数）
(stringp "hello")   ; => T   （是否为字符串）
(characterp #\A)    ; => T   （是否为字符）
(symbolp 'foo)      ; => T   （是否为符号）
(listp '(1 2 3))    ; => T   （是否为列表，NIL 也返回 T）
(consp '(1 2 3))    ; => T   （是否为非空 cons cell）
(consp '())         ; => NIL （空列表不是 cons cell）
(null '())          ; => T   （是否为 NIL/空列表）
(atom 42)           ; => T   （是否为原子，即非 cons cell）
(atom '(1 2))       ; => NIL （cons cell 不是原子）
(vectorp #(1 2 3))  ; => T   （是否为向量）
(arrayp #(1 2 3))   ; => T   （向量也是数组）
(functionp #'+)     ; => T   （是否为函数对象）
(boundp '*count*)   ; => T   （动态变量是否有值，用于检查 DEFVAR 的未绑定情况）
(fboundp 'print)    ; => T   （符号的函数槽是否有值）

;;; ========== 相等谓词（这是 CL 最重要的知识点之一！） ==========

;; EQ：指针相等（最严格）
;; 检查两个对象是否是内存中的同一个对象
;; 可靠用于：符号、NIL、T
;; 不可靠用于：数字、字符串（实现可以创建副本）
(eq 'foo 'foo)        ; => T    （符号被驻留，永远是同一对象）
(eq '() NIL)          ; => T    （'() 就是 NIL）
(eq "hello" "hello")  ; => 未定义！可能 T 可能 NIL（实现相关）
(eq 1 1)              ; => 未定义！（小整数通常缓存，但不保证）

;; EQL：值相等（比 EQ 宽松）
;; EQ 的超集：同类型数字相等、字符相等，也用于符号
;; ▶ 这是 CL 默认的相等判断（如 MEMBER、ASSOC 默认使用 EQL）
(eql 'foo 'foo)       ; => T
(eql 42 42)           ; => T    （同类型整数）
(eql 42 42.0)         ; => NIL  ← 注意！类型不同，EQL 为假
(eql #\A #\A)         ; => T    （字符）
(eql "hello" "hello") ; => 未定义（字符串不保证同一对象）

;; EQUAL：结构相等（比 EQL 宽松）
;; 递归比较列表/字符串/位向量的内容
;; ▶ 字符串比较（大小写敏感）
(equal '(1 2 3) '(1 2 3))    ; => T    （列表内容相同）
(equal "hello" "hello")       ; => T    （字符串内容相同）
(equal "hello" "HELLO")       ; => NIL  （大小写敏感）
(equal 42 42)                 ; => T    （调用 EQL）
(equal 42 42.0)               ; => NIL  （类型不同）

;; EQUALP：宽松相等（最宽松）
;; 在 EQUAL 基础上：忽略大小写、数字类型可以不同
(equalp "hello" "HELLO")  ; => T    （忽略大小写）
(equalp 42 42.0)           ; => T    （数字值相等即可）
(equalp #(1 2) #(1 2))    ; => T    （向量内容相同）

;; 选择指南：
;; 比较符号/NIL → EQ
;; 比较字符、数字（同类型）→ EQL（默认）
;; 比较列表、字符串内容 → EQUAL
;; 忽略大小写/类型的宽松比较 → EQUALP
```

## 3.2 比较运算

```lisp
;;; ============================================================
;;; 比较运算 —— 数字比较与通用比较
;;; ============================================================

;;; ========== 数字比较（支持混合类型，可多参数） ==========

;; = ：数值相等（不同类型数字可比较）
(= 42 42)         ; => T
(= 42 42.0)       ; => T    ← 注意：与 EQL 不同！数值相等即可
(= 1 2)           ; => NIL
(= 1 1 1 1)       ; => T    （多参数，全部相等）

;; /= ：不等于（任意两个参数都不相等则为 T）
(/= 1 2)          ; => T
(/= 1 1)          ; => NIL
(/= 1 2 3)        ; => T    （三个两两不等）
(/= 1 2 1)        ; => NIL  （1 和 1 相等）

;; < > <= >= ：大小比较（支持多参数，形成链式比较）
(< 1 2)           ; => T
(< 1 2 3 4)       ; => T    （链式：1<2<3<4）
(< 1 3 2)         ; => NIL  （3<2 为假）
(>= 5 5 4 3)      ; => T    （5>=5>=4>=3）

;;; ========== 字符串比较 ==========

;; 大小写敏感版本
(string= "hello" "hello")    ; => T
(string< "apple" "banana")   ; => 5  （返回第一个不同处的位置，非 T/NIL！）
                              ;        若 "apple" < "banana" 返回数字，否则 NIL
(string> "z" "a")            ; => 1
(string<= "abc" "abc")       ; => 3  （相等时返回字符串长度）
(string/= "a" "b")           ; => 0  （返回第一个不同处位置）

;; 大小写不敏感版本（加 -EQUAL 或 -LESSP 等后缀）
(string-equal "Hello" "hello")    ; => T
(string-lessp "apple" "BANANA")   ; => 5

;;; ========== 通用比较（任意类型，基于 EQ/EQUAL 实现）==========
;; Common Lisp 没有内置通用的 < > 比较（不像 Python 的 cmp）
;; 但可以用 SORT 和自定义比较函数处理
```

## 3.3 判断结构

```lisp
;;; ============================================================
;;; 判断结构 —— 条件分支的完整工具箱
;;; ============================================================

;;; ========== IF：最基本的双分支条件 ==========

;; 语法：(if 条件 then-表达式 [else-表达式])
;; ▶ 若条件为真（非 NIL），求值 then-表达式并返回
;; ▶ 若条件为假（NIL），求值 else-表达式并返回（若省略则返回 NIL）
;; ▶ 每个分支只能有一个表达式！若需多个表达式，使用 PROGN

(if (> 5 3)
    "5 大于 3"    ; then 分支
    "5 不大于 3") ; else 分支
; => "5 大于 3"

;; 省略 else（条件为假时返回 NIL）
(if NIL "never reached")  ; => NIL

;; 多表达式分支：使用 PROGN 包裹
;; PROGN：顺序求值多个表达式，返回最后一个的值
(if (> 5 3)
    (progn
      (print "条件为真")    ; 副作用
      (print "执行第二步")   ; 副作用
      42)                    ; 返回值
    (progn
      (print "条件为假")
      0))

;;; ========== WHEN / UNLESS：单分支条件 ==========

;; WHEN：条件为真时执行，等价于 (if 条件 (progn ...) NIL)
;; ▶ 隐式包含 PROGN，无需手动添加
;; ▶ 无 else 分支
(when (> 5 3)
  (print "Step 1")     ; 多个表达式自动顺序执行
  (print "Step 2")
  "final value")       ; 返回最后一个表达式的值
; 输出: Step 1  Step 2，返回 "final value"

(when NIL
  (print "never"))     ; 不执行，返回 NIL

;; UNLESS：条件为假时执行（WHEN 的逻辑反面）
;; 等价于 (when (not 条件) ...)
(unless (= 1 2)
  (print "1 不等于 2")
  "correct!")

;;; ========== COND：多分支条件（elif 链） ==========

;; 语法：(cond (条件1 结果1...) (条件2 结果2...) ... (T 默认值))
;; ▶ 依次检查每个条件，执行第一个为真的分支
;; ▶ 最后一个 (T ...) 作为 else 子句（T 永远为真）
;; ▶ 每个子句可以有多个表达式（隐式 PROGN）

(let ((x 75))
  (cond
    ((>= x 90) "A")     ; 条件1：x >= 90
    ((>= x 80) "B")     ; 条件2：x >= 80
    ((>= x 70) "C")     ; 条件3：x >= 70（x=75，此条件为真）
    ((>= x 60) "D")
    (T "F")))            ; T 作为默认 else，返回 "F"
; => "C"

;; COND 的特殊形式：条件即结果
;; 如果条件子句只有一个条件（无结果表达式），条件本身若为真则被返回
(cond
  (NIL)          ; 条件为假，跳过
  (42)           ; 条件 42 为真，返回 42（没有额外的结果表达式）
  (T "default"))
; => 42

;;; ========== CASE：基于值的分支（类似 switch） ==========

;; 语法：(case 键表达式 (键或键列表 结果...) ... (otherwise 默认值))
;; ▶ 使用 EQL 比较（所以可靠用于：符号、整数、字符）
;; ▶ 键列表：用括号包含多个键值，匹配任一即执行
;; ▶ OTHERWISE 或 T：默认分支

(let ((day 'wednesday))
  (case day
    ((monday tuesday wednesday thursday friday)  ; 工作日（键列表）
     "Weekday")
    ((saturday sunday)                           ; 周末（键列表）
     "Weekend")
    (otherwise                                  ; 默认分支
     "Unknown day")))
; => "Weekday"

(let ((n 2))
  (case n
    (1 "one")
    (2 "two")           ; n=2，匹配此分支
    (3 "three")
    (otherwise "other")))
; => "two"

;; ⚠️ CASE 使用 EQL 比较，对字符串不可靠！
;; 对字符串比较应使用 COND + STRING=

;;; ========== ECASE / CCASE：严格版 CASE ==========

;; ECASE（Exhaustive CASE）：若无匹配则发出 ERROR 条件
;; 没有 OTHERWISE 子句，必须覆盖所有可能值
(let ((color 'red))
  (ecase color
    (red   "#FF0000")
    (green "#00FF00")
    (blue  "#0000FF")))
; => "#FF0000"

;; CCASE（Correctable CASE）：若无匹配则发出可纠正的 ERROR 条件
;; 用户可以在调试器中提供新值

;;; ========== AND / OR 作为条件控制 ==========

;; AND/OR 的短路特性使其可用作条件控制
;; 惯用法：(and 条件 副作用表达式)
(and (> 5 3) (print "5 > 3"))   ; 打印并返回 "5 > 3" 对象
(and (> 1 3) (print "never"))   ; => NIL，print 不执行

;;; ========== TYPECASE：基于类型的分支 ==========

;; 根据对象的类型分支
(let ((x 3.14))
  (typecase x
    (integer "整数")
    (float   "浮点数")    ; x 是浮点，匹配此分支
    (string  "字符串")
    (t       "未知类型")))
; => "浮点数"
```

---

# 4. 核心抽象

## 4.1 函数

```lisp
;;; ============================================================
;;; 函数 —— Common Lisp 的一等公民
;;; ============================================================

;;; ========== DEFUN：定义具名函数 ==========

;; 语法：(defun 函数名 (参数列表) [文档字符串] 函数体...)
;; ▶ 返回最后一个表达式的值
;; ▶ 函数体是隐式的 PROGN

(defun square (x)
  "计算 x 的平方。"   ; 文档字符串（可选，用于 DOCUMENTATION 函数查询）
  (* x x))            ; 函数体，(* x x) 的值就是返回值

(square 5)    ; => 25
(documentation 'square 'function)  ; => "计算 x 的平方。"

;;; ========== 参数列表详解 ==========

;; --- 必需参数（Ordinary Parameters） ---
(defun add (a b)      ; a 和 b 是必需参数
  (+ a b))

;; --- &OPTIONAL：可选参数（& 符号引入 lambda 列表关键字） ---
;; &optional 后的参数可以不传，有默认值
;; 语法：参数名 或 (参数名 默认值) 或 (参数名 默认值 提供了吗的变量)
(defun greet (name &optional (greeting "Hello"))
  ;; 若不传 greeting，使用默认值 "Hello"
  (format nil "~a, ~a!" greeting name))

(greet "Alice")            ; => "Hello, Alice!"
(greet "Bob" "Goodbye")    ; => "Goodbye, Bob!"

;; 带"是否提供"标志的可选参数：
(defun make-point (x &optional (y 0 y-provided-p))
  ;; Y-PROVIDED-P 为 T 表示调用者显式传入了 y 值
  (if y-provided-p
      (format nil "2D Point (~a, ~a)" x y)
      (format nil "1D Point (~a)" x)))

(make-point 3)      ; => "1D Point (3)"
(make-point 3 4)    ; => "2D Point (3, 4)"
(make-point 3 0)    ; => "2D Point (3, 0)"  ← y-provided-p 为 T

;; --- &REST：剩余参数（收集所有额外参数到一个列表） ---
;; 类似 Python 的 *args
(defun my-list (&rest items)
  ;; ITEMS 是一个包含所有传入参数的列表
  items)

(my-list 1 2 3 4 5)    ; => (1 2 3 4 5)
(my-list)              ; => NIL（空列表）

(defun sum (&rest numbers)
  ;; APPLY：将列表展开为参数传给函数
  (apply #'+ numbers))   ; #' 是 FUNCTION 的读取宏，获取函数对象

(sum 1 2 3 4 5)    ; => 15

;; --- &KEY：关键字参数（命名参数，顺序无关） ---
;; 语法：&key 参数名 或 (参数名 默认值) 或 ((关键字名 变量名) 默认值)
(defun create-user (&key (name "Anonymous") (age 0) (admin nil))
  ;; NAME、AGE、ADMIN 是关键字参数，调用时用 :name 等指定
  (list :name name :age age :admin admin))

(create-user :name "Alice" :age 30)          ; => (:NAME "Alice" :AGE 30 :ADMIN NIL)
(create-user :admin T :name "Bob")           ; => (:NAME "Bob" :AGE 0 :ADMIN T)  （顺序无关）
(create-user)                                ; => (:NAME "Anonymous" :AGE 0 :ADMIN NIL)

;; &KEY 允许未知关键字（用 &allow-other-keys）：
(defun flexible-fn (&key x y &allow-other-keys)
  (list x y))
(flexible-fn :x 1 :y 2 :z 3 :w 4)  ; => (1 2)，:z :w 被忽略

;; --- 混合参数顺序规则 ---
;; 必需参数 → &optional → &rest → &key
;; ⚠️ 不建议同时混用 &optional 和 &key，行为令人困惑

(defun complex-fn (required &optional opt &rest rest &key k1 k2)
  (list required opt rest k1 k2))

;;; ========== RETURN-FROM：从函数提前返回 ==========

(defun find-first-positive (lst)
  "找到列表中第一个正数，找不到返回 NIL。"
  (dolist (x lst)         ; DOLIST：遍历列表（详见第 5 章）
    (when (> x 0)
      (return-from find-first-positive x)))  ; 提前返回
  NIL)                    ; 若未找到，到达此处返回 NIL

(find-first-positive '(-3 -1 0 5 -2))  ; => 5

;;; ========== LAMBDA：匿名函数 ==========

;; LAMBDA 创建一个没有名字的函数对象
;; 语法：(lambda (参数列表) 函数体...)
;; ▶ LAMBDA 本身就是一个函数，可以直接调用或传递

;; 直接调用 lambda（使用 FUNCALL）
(funcall (lambda (x) (* x x)) 5)    ; => 25
;; FUNCALL：用函数对象调用函数（当函数存储在变量中时必须用 FUNCALL）

;; 也可以用 #' + 立即调用
((lambda (x y) (+ x y)) 3 4)        ; => 7  （在 REPL 中直接调用）

;; LAMBDA 作为参数传递（高阶函数）
(mapcar (lambda (x) (* x x))
        '(1 2 3 4 5))
; MAPCAR：将函数应用于列表每个元素，返回新列表
; => (1 4 9 16 25)

;; LAMBDA 的参数列表与 DEFUN 完全相同（支持 &optional &rest &key）
(mapcar (lambda (x &optional (factor 2))
          (* x factor))
        '(1 2 3))
; => (2 4 6)  （只传了一个参数，factor 使用默认值 2）

;;; ========== 函数作为对象 ==========

;; #' 读取宏（FUNCTION 的简写）：获取函数对象
(defun double (x) (* 2 x))
#'double           ; => #<FUNCTION DOUBLE>  （函数对象）
'double            ; => DOUBLE              （只是符号，不是函数！）

;; FUNCALL：用函数对象调用函数，参数单独传入
(funcall #'double 5)             ; => 10
(let ((fn #'double))             ; 将函数存入变量
  (funcall fn 7))                ; => 14

;; APPLY：用函数对象调用函数，最后一个参数是参数列表
(apply #'+ '(1 2 3 4))           ; => 10
(apply #'max 1 2 '(3 4 5))       ; => 5（前面的参数 1,2 会被加入列表头）

;; FUNCTION 命名空间与 VALUE 命名空间分离（Lisp-2）
;; ▶ 这是 CL 与 Scheme 的重要区别
(defun foo (x) (* x 2))
(let ((foo 100))          ; 变量 foo 和函数 foo 共存！互不干扰
  (list foo               ; => 100  （变量空间）
        (funcall #'foo foo)))  ; => 200  （函数空间，#' 访问函数）

;;; ========== FLET / LABELS：局部函数定义 ==========

;; FLET：定义局部函数，函数体内不能互相引用（类似 LET）
(flet ((square (x) (* x x))
       (cube (x) (* x x x)))
  (+ (square 3) (cube 2)))    ; => 9 + 8 = 17

;; LABELS：定义局部函数，函数可以互相引用和递归（类似 LET*）
;; ▶ 用于局部递归函数，这是 FLET 做不到的
(labels ((factorial (n)
           (if (<= n 1)
               1
               (* n (factorial (- n 1))))))   ; 递归调用自身
  (factorial 5))  ; => 120
```

## 4.2 关键字与符号

```lisp
;;; ============================================================
;;; 符号（Symbol）与关键字（Keyword）
;;; 符号是 Lisp 的核心——代码即数据的基石
;;; ============================================================

;;; ========== 符号 ==========

;; 符号是 Lisp 的基本标识符类型，不同于字符串
;; ▶ 符号名默认转为大写（ANSI CL 标准）
;; ▶ 符号被驻留（interned）：相同名字的符号是同一个对象（EQ 相等）
;; ▶ 符号有多个"槽"：
;;   - 符号名（Symbol Name）
;;   - 值槽（Value Cell）：存储变量值
;;   - 函数槽（Function Cell）：存储函数
;;   - 属性列表（Property List）：存储额外元数据
;;   - 包（Package）：所属命名空间

'hello          ; 符号 HELLO
'my-var         ; 符号 MY-VAR（连字符是合法符号字符）
'*global*       ; 符号 *GLOBAL*
'+constant+     ; 符号 +CONSTANT+
'camelCase      ; 符号 CAMELCASE（大写化）

;; 保留大小写：用竖线 | 包裹
'|CaseSensitive|    ; 符号名为 CaseSensitive（保留大小写）
'|hello world|      ; 符号名为 "hello world"（包含空格）

;; 符号操作函数
(symbol-name 'hello)          ; => "HELLO"   （获取符号名字符串）
(symbol-value '*max-retries*) ; => 5         （获取符号的变量值）
(symbol-function 'square)     ; => #<FUNCTION SQUARE>（获取函数）

;; 属性列表（plist）：给符号附加任意元数据
(setf (get 'my-sym 'color) 'red)      ; 设置属性 COLOR 的值为 RED
(get 'my-sym 'color)                   ; => RED
(get 'my-sym 'size)                    ; => NIL（未设置）
(get 'my-sym 'size 42)                 ; => 42 （默认值）
(symbol-plist 'my-sym)                 ; => (COLOR RED)

;; GENSYM：生成唯一符号（宏编写时避免变量捕获的关键）
(gensym)       ; => #:G1234  （每次调用生成不同的符号）
(gensym "X-") ; => #:X-1235 （带前缀）
;; #: 前缀表示"未驻留符号"，不在任何包中

;;; ========== 关键字符号 ==========

;; 关键字是特殊的符号，存在于 KEYWORD 包中
;; ▶ 以冒号 : 开头
;; ▶ 永远自求值（对自身求值，不需要 '）
;; ▶ 常用于：关键字参数、属性列表、枚举值

:name      ; 关键字 :NAME，求值结果是它自身
:age
:type
:error
:ok

(eq :name :name)       ; => T   （关键字也是被驻留的符号）
(symbol-name :name)    ; => "NAME"
(keywordp :name)       ; => T   （是否为关键字的谓词）
(keywordp 'name)       ; => NIL

;; 关键字作为枚举值
(defun describe-season (season)
  (case season
    (:spring "温暖的春天")
    (:summer "炎热的夏天")
    (:autumn "凉爽的秋天")
    (:winter "寒冷的冬天")))

(describe-season :autumn)  ; => "凉爽的秋天"

;;; ========== 包（Package）——符号的命名空间 ==========

;; 包是符号的容器，避免命名冲突
;; 内置重要的包：
;; COMMON-LISP (CL)：所有标准函数/特殊形式
;; COMMON-LISP-USER (CL-USER)：默认工作包
;; KEYWORD：所有关键字

(package-name *package*)         ; => "COMMON-LISP-USER"

;; IN-PACKAGE：切换当前包
(in-package :cl-user)            ; 切换到 CL-USER 包

;; DEFPACKAGE：定义新包
(defpackage :my-app
  (:use :cl)                     ; :USE 继承包的所有导出符号
  (:export #:greet               ; #:greet 是未驻留符号，用于包定义
           #:farewell))

;; 包限定符号：package:symbol
cl:list     ; CL 包的 LIST 函数
cl:+        ; CL 包的 + 函数
```

## 4.3 列表与 Cons Cell

```lisp
;;; ============================================================
;;; 列表与 Cons Cell —— Lisp 的灵魂
;;; "LISP" = "LISt Processing"
;;; ============================================================

;;; ========== Cons Cell 的物理结构 ==========

;; CONS CELL 是 Lisp 列表的基本构建块
;; 它是一个包含两个指针的内存单元：
;;
;;  +-------+-------+
;;  |  CAR  |  CDR  |
;;  +-------+-------+
;;     ↓         ↓
;;   第一个元素  下一个 Cons Cell（或 NIL）
;;
;; CAR（Contents of Address Register）：传统上指第一个元素
;; CDR（Contents of Decrement Register）：传统上指剩余部分（历史名称）

;; CONS：创建一个 Cons Cell
(cons 1 2)         ; => (1 . 2)   ← 点对（dotted pair），CDR 不是列表
(cons 1 '(2 3))    ; => (1 2 3)   ← CDR 是列表，显示为普通列表

;; 理解列表的物理存储：
;; '(1 2 3) 实际上是：
;;
;;  [1 | •]→[2 | •]→[3 | NIL]
;;
;; 即：(cons 1 (cons 2 (cons 3 NIL)))

(cons 1 (cons 2 (cons 3 nil)))  ; => (1 2 3)

;; CAR/CDR：访问 Cons Cell 的两个部分
(car '(1 2 3))     ; => 1        （第一个元素）
(cdr '(1 2 3))     ; => (2 3)    （剩余列表）
(car '(1 . 2))     ; => 1        （点对的 CAR）
(cdr '(1 . 2))     ; => 2        （点对的 CDR）
(car NIL)          ; => NIL      （空列表的 CAR 是 NIL）
(cdr NIL)          ; => NIL      （空列表的 CDR 是 NIL）

;; FIRST/SECOND/.../TENTH：别名（更具可读性）
(first  '(a b c d))   ; => A
(second '(a b c d))   ; => B
(third  '(a b c d))   ; => C
(fourth '(a b c d))   ; => D
(rest   '(a b c d))   ; => (B C D)  （等同于 CDR）

;; C*R 函数：CAR/CDR 的组合（最多 4 层）
;; 读法：从右向左读，A=CAR，D=CDR
(cadr '(1 2 3))    ; => 2   (car (cdr '(1 2 3)))，第二个元素
(caddr '(1 2 3))   ; => 3   (car (cdr (cdr ...)))，第三个元素
(cddr '(1 2 3))    ; => (3) (cdr (cdr ...))，从第三个开始的列表
(caar '((1 2) 3))  ; => 1   (car (car ...))，第一个元素的第一个元素
(cadar '((1 2) 3)) ; => 2   (car (cdr (car ...)))

;;; ========== 列表构造 ==========

;; LIST：直接构造列表
(list 1 2 3)           ; => (1 2 3)
(list 'a "hello" 42)   ; => (A "hello" 42)  （可以混合类型）
(list)                 ; => NIL  （无参数返回空列表）

;; LIST*：最后一个参数作为尾部（类似 Python 的 [a, b, *rest]）
(list* 1 2 '(3 4))     ; => (1 2 3 4)
(list* 1 2 3)          ; => (1 2 . 3)  （尾部不是列表，形成点对）

;; APPEND：连接多个列表（复制除最后一个外的所有列表）
(append '(1 2) '(3 4) '(5 6))  ; => (1 2 3 4 5 6)
(append '(1 2) nil)             ; => (1 2)
(append '(1 2) 3)               ; => (1 2 . 3)  （尾部是非列表，点对）

;; NCONC：破坏性 APPEND，修改第一个列表的最后一个 CDR
;; ⚠️ 会修改参数，使用前确认不需要保留原列表

;; COPY-LIST：浅复制列表（复制 cons 结构，不复制元素）
(copy-list '(1 2 3))    ; => (1 2 3)  （新的 cons cell，相同元素）

;; COPY-TREE：深复制（递归复制所有 cons cell）

;;; ========== 列表访问 ==========

;; NTH：按位置访问（从 0 开始）
(nth 0 '(a b c))     ; => A  （等同于 FIRST）
(nth 2 '(a b c))     ; => C  （等同于 THIRD）

;; NTHCDR：从第 n 个 CDR 开始的子列表
(nthcdr 2 '(a b c d))   ; => (C D)

;; LAST：返回最后一个 Cons Cell
(last '(1 2 3))      ; => (3)   （注意返回的是 Cons Cell，不是元素！）
(car (last '(1 2 3))); => 3    （获取最后一个元素）

;; LENGTH：列表长度
(length '(1 2 3))    ; => 3
(length nil)         ; => 0

;;; ========== 列表搜索 ==========

;; MEMBER：查找元素，返回从该元素开始的子列表，或 NIL
;; 默认使用 EQL 比较
(member 3 '(1 2 3 4 5))      ; => (3 4 5)
(member 'b '(a b c))          ; => (B C)
(member "b" '("a" "b" "c"))   ; => NIL！  （EQL 对字符串不可靠）
(member "b" '("a" "b" "c") :test #'equal)  ; => ("b" "c")  （指定 EQUAL）

;; FIND：查找元素，返回该元素本身或 NIL
(find 3 '(1 2 3 4))              ; => 3
(find 'x '(a b c))               ; => NIL
(find "b" '("a" "b" "c") :test #'equal)  ; => "b"

;; POSITION：查找元素位置（从 0 开始的索引）
(position 'b '(a b c d))         ; => 1
(position #\l "hello" :test #'char=)  ; => 2

;; ASSOC：在关联列表中查找键（关联列表是 ((key . value) ...) 形式）
(assoc 'b '((a . 1) (b . 2) (c . 3)))  ; => (B . 2)
(cdr (assoc 'b '((a . 1) (b . 2))))    ; => 2  （取出值）

;;; ========== 列表处理高阶函数 ==========

;; MAPCAR：映射函数到列表每个元素，返回新列表
(mapcar #'sqrt '(1 4 9 16 25))    ; => (1.0 2.0 3.0 4.0 5.0)
(mapcar #'+ '(1 2 3) '(10 20 30)) ; => (11 22 33)  （多列表）

;; MAPC：与 MAPCAR 类似，但仅为副作用，返回第一个列表
(mapc (lambda (x) (print x)) '(1 2 3))  ; 打印 1 2 3

;; MAPLIST：映射函数到列表的每个 CDR 子列表
(maplist #'identity '(a b c))  ; => ((A B C) (B C) (C))

;; REMOVE：返回删除了指定元素的新列表（非破坏性）
(remove 3 '(1 2 3 4 3 5))         ; => (1 2 4 5)
(remove 3 '(1 2 3 4 3 5) :count 1); => (1 2 4 3 5)  （只删一个）

;; REMOVE-IF：删除满足谓词的元素
(remove-if #'evenp '(1 2 3 4 5 6))   ; => (1 3 5)

;; DELETE：破坏性版的 REMOVE

;; SUBSTITUTE：替换元素
(substitute 'X 3 '(1 2 3 4 3 5))   ; => (1 2 X 4 X 5)

;; SORT：破坏性排序（会修改原列表！建议先 COPY-LIST）
(sort (copy-list '(3 1 4 1 5 9 2)) #'<)  ; => (1 1 2 3 4 5 9)
(sort (copy-list '("b" "a" "c")) #'string<)

;; REDUCE：折叠（类似 Python 的 functools.reduce）
(reduce #'+ '(1 2 3 4 5))          ; => 15
(reduce #'* '(1 2 3 4 5))          ; => 120
(reduce #'max '(3 1 4 1 5 9 2))    ; => 9
(reduce #'+ '() :initial-value 0)  ; => 0  （空列表时的初始值）

;; EVERY / SOME / NOTANY / NOTEVERY：列表谓词
(every  #'numberp '(1 2 3))    ; => T   （所有元素都满足）
(some   #'evenp   '(1 3 5 4))  ; => T   （至少一个满足，返回满足的元素）
(notany #'evenp   '(1 3 5))    ; => T   （没有任何元素满足）
(notevery #'oddp  '(1 3 5 4))  ; => T   （不是全部满足）

;;; ========== 破坏性操作 ==========

;; RPLACA / RPLACD：原地修改 CAR/CDR（罕用，通常用 SETF）
(let ((pair (cons 1 2)))
  (rplaca pair 10)  ; 修改 CAR
  pair)             ; => (10 . 2)

;; SETF + CAR/CDR：更现代的写法
(let ((lst (list 1 2 3)))
  (setf (car lst) 99)     ; 修改第一个元素
  (setf (cadr lst) 88)    ; 修改第二个元素
  lst)                    ; => (99 88 3)
```

## 4.4 数组与向量

```lisp
;;; ============================================================
;;; 数组（Array）与向量（Vector）
;;; ============================================================

;;; ========== 向量（一维数组） ==========

;; #( ) 字面量：创建简单向量
#(1 2 3 4 5)                    ; 不可调整大小的向量

;; MAKE-ARRAY：创建数组（最通用的方式）
;; :INITIAL-ELEMENT 指定初始值
;; :ADJUSTABLE 指定是否可调整大小
;; :FILL-POINTER 指定填充指针（用于可增长的向量）
(make-array 5)                  ; => #(0 0 0 0 0)  （5个元素，默认为 0）
(make-array 5 :initial-element 'x)  ; => #(X X X X X)
(make-array 3 :initial-contents '(10 20 30))  ; => #(10 20 30)

;; 可调整大小的向量（类似动态数组）
(defparameter *dyn-vec*
  (make-array 3
              :fill-pointer 0     ; 当前有效长度为 0
              :adjustable t       ; 允许调整大小
              :element-type t))   ; 元素类型为 T（任意类型）

;; VECTOR-PUSH-EXTEND：向动态向量追加元素
(vector-push-extend 'a *dyn-vec*)   ; => 0  （返回插入位置）
(vector-push-extend 'b *dyn-vec*)   ; => 1
(vector-push-extend 'c *dyn-vec*)   ; *dyn-vec* => #(A B C)

;; VECTOR-POP：弹出最后一个元素
(vector-pop *dyn-vec*)              ; => C，*dyn-vec* => #(A B)

;; AREF：访问数组元素（通用，适用于所有维度）
(aref #(10 20 30) 0)    ; => 10
(aref #(10 20 30) 2)    ; => 30

;; SVREF：访问简单向量（比 AREF 快，因为不做通用检查）
(svref #(10 20 30) 1)   ; => 20

;; SETF + AREF：修改数组元素
(let ((v (vector 1 2 3)))   ; VECTOR 函数创建向量
  (setf (aref v 1) 99)
  v)                        ; => #(1 99 3)

;; LENGTH：向量/字符串/列表的长度
(length #(1 2 3))    ; => 3
(length "hello")     ; => 5

;; ARRAY-LENGTH：数组维度大小（对多维数组用 ARRAY-DIMENSION）
(array-dimension #(1 2 3) 0)    ; => 3  （第 0 维的大小）

;;; ========== 多维数组 ==========

;; 二维数组（矩阵）
(make-array '(3 3) :initial-element 0)
; => #2A((0 0 0) (0 0 0) (0 0 0))
; #2A 前缀表示 2 维数组

;; :INITIAL-CONTENTS 初始化多维数组
(defparameter *matrix*
  (make-array '(2 3)
              :initial-contents '((1 2 3)
                                  (4 5 6))))
; *matrix* => #2A((1 2 3) (4 5 6))

;; AREF 访问多维数组（提供多个索引）
(aref *matrix* 0 1)     ; => 2   （第 0 行，第 1 列）
(aref *matrix* 1 2)     ; => 6   （第 1 行，第 2 列）

;; SETF 修改
(setf (aref *matrix* 0 0) 99)

;; ARRAY-DIMENSIONS：返回所有维度大小的列表
(array-dimensions *matrix*)   ; => (2 3)

;; ARRAY-RANK：数组维数
(array-rank *matrix*)         ; => 2

;; ARRAY-TOTAL-SIZE：元素总数
(array-total-size *matrix*)   ; => 6

;;; ========== 字符串（字符数组） ==========

;; 字符串本质上是字符的一维数组
(aref "hello" 0)              ; => #\h
(char "hello" 1)              ; => #\e  （CHAR 专用于字符串）
(setf (char *mutable-str* 0) #\H)   ; 修改字符串（必须是可变字符串）

;; 字符串操作
(string-upcase "hello")       ; => "HELLO"（返回新字符串）
(string-downcase "HELLO")     ; => "hello"
(string-capitalize "hello world")  ; => "Hello World"

(concatenate 'string "hello" " " "world")  ; => "hello world"
;; CONCATENATE 的第一个参数是结果类型

(subseq "hello world" 6)         ; => "world"   （从位置 6 到末尾）
(subseq "hello world" 0 5)       ; => "hello"   （从 0 到 5，不含 5）

(string-trim " " "  hello  ")    ; => "hello"   （去除首尾空格）
(string-trim '(#\Space #\Tab #\Newline) "  hello  ")  ; 去除多种空白

;; 字符串查找
(search "lo" "hello world")       ; => 3  （返回起始位置）
(position #\l "hello")            ; => 2  （第一个 l 的位置）
```

---

# 5. 进阶

## 5.1 循环

```lisp
;;; ============================================================
;;; 循环 —— Common Lisp 拥有最强大的循环系统
;;; ============================================================

;;; ========== DOTIMES：固定次数迭代 ==========

;; 语法：(dotimes (变量 计数值 [返回值]) 循环体...)
;; 变量从 0 迭代到 计数值-1
(dotimes (i 5)
  (format t "i = ~a~%" i))
; 输出: i=0  i=1  i=2  i=3  i=4

;; 带返回值
(dotimes (i 10 "done")    ; 循环结束后返回 "done"
  (when (= i 5)
    (return "early exit")))  ; RETURN：从 DOTIMES/DOLIST 提前退出
; => "early exit"（i=5 时 RETURN 被调用）

;;; ========== DOLIST：遍历列表 ==========

;; 语法：(dolist (变量 列表 [返回值]) 循环体...)
(dolist (x '(apple banana cherry))
  (format t "Fruit: ~a~%" x))

;; 带返回值并提前退出
(dolist (x '(1 2 3 4 5) "not found")
  (when (> x 3)
    (return x)))    ; => 4

;;; ========== DO：通用迭代（最底层的循环原语） ==========

;; 语法：(do ((var init step)...) (终止条件 返回值...) 循环体...)
;; ▶ 每次迭代后，并行更新所有变量（类似 LET 的并行绑定）

;; 计算 0 到 9 的和
(do ((i 0 (+ i 1))         ; i 从 0 开始，每次加 1
     (sum 0 (+ sum i)))    ; sum 从 0 开始，每次加 i
    ((= i 10) sum)         ; 终止条件：i=10，返回 sum
  ;; 循环体（这里为空）
  )
; => 45

;; 终止条件为真时，执行返回值表达式并退出
;; 循环体在终止条件之后执行（若条件一开始就为真，循环体不执行）

;; DO* ：顺序更新变量（类似 LET*）
(do* ((i 0 (+ i 1))
      (j (* i 2) (* i 2)))   ; j 依赖当前迭代的 i（已更新）
     ((>= i 3))
  (format t "i=~a j=~a~%" i j))

;;; ========== LOOP：终极循环宏 ==========

;; LOOP 是 Common Lisp 中最强大也最复杂的宏
;; 它有两种形式：简单形式和完整形式

;; --- 简单形式：无限循环 ---
;; (loop 循环体...) ← 永久循环，需要 RETURN 退出
(let ((i 0))
  (loop
    (when (>= i 5) (return i))   ; RETURN 退出 LOOP
    (print i)
    (incf i)))

;; --- 完整形式：声明式循环语言 ---

;; FOR ... FROM ... TO/BELOW/DOWNTO/BY：数值迭代
(loop for i from 1 to 5           ; i 从 1 到 5（含 5）
      do (format t "~a " i))
; 输出: 1 2 3 4 5

(loop for i from 0 below 5        ; BELOW：不含上界（0 到 4）
      collect i)                   ; COLLECT：收集每次迭代的值为列表
; => (0 1 2 3 4)

(loop for i from 10 downto 1 by 2  ; DOWNTO：递减，BY：步长
      collect i)
; => (10 8 6 4 2)

;; FOR ... IN：遍历列表
(loop for x in '(1 2 3 4 5)
      collect (* x x))
; => (1 4 9 16 25)

;; FOR ... ON：遍历列表的每个 CDR
(loop for tail on '(a b c)
      collect (car tail))
; => (A B C)

;; FOR ... ACROSS：遍历向量/字符串
(loop for ch across "hello"
      collect ch)
; => (#\h #\e #\l #\l #\o)

;; FOR ... IN 与 FOR ... IN 并行迭代多个列表：
(loop for x in '(1 2 3)
      for y in '(10 20 30)
      collect (+ x y))
; => (11 22 33)

;; WITH：在 LOOP 中声明局部变量（只初始化一次）
(loop with result = '()           ; WITH 声明变量，循环开始时初始化一次
      for i from 1 to 5
      do (push i result)
      finally (return (nreverse result)))  ; FINALLY：循环结束后执行
; => (1 2 3 4 5)

;; WHEN/UNLESS：循环内的条件过滤
(loop for i from 1 to 10
      when (evenp i)         ; WHEN：只在条件满足时执行后面的操作
      collect i)
; => (2 4 6 8 10)

(loop for i from 1 to 10
      unless (evenp i)       ; UNLESS：条件不满足时执行
      sum i)                 ; SUM：累加
; => 25  （1+3+5+7+9）

;; SUM / COUNT / MAXIMIZE / MINIMIZE：聚合操作
(loop for i from 1 to 100
      sum i)                 ; => 5050

(loop for x in '(3 1 4 1 5 9 2 6)
      maximize x)            ; => 9
      
(loop for x in '(3 1 4 1 5 9 2 6)
      minimize x)            ; => 1

(loop for x in '(1 2 3 4 5)
      count (evenp x))       ; => 2  （偶数的个数）

;; WHILE / UNTIL：条件控制
(loop for i from 0
      while (< i 5)          ; WHILE：条件为真时继续
      collect i)
; => (0 1 2 3 4)

(loop for i from 0
      until (>= i 5)         ; UNTIL：条件为真时停止
      collect i)
; => (0 1 2 3 4)

;; THEREIS / ALWAYS / NEVER：短路布尔聚合
(loop for x in '(2 4 6 8)
      always (evenp x))      ; => T  （所有元素都是偶数）

(loop for x in '(1 3 5 4)
      thereis (evenp x))     ; => T  （存在偶数，返回 T 并停止）

(loop for x in '(1 3 5)
      never (evenp x))       ; => T  （从未有偶数）

;; 嵌套循环（用标签控制 RETURN）
(block outer                  ; BLOCK 创建命名块
  (loop for i from 1 to 3
        do (loop for j from 1 to 3
                 do (format t "(~a,~a) " i j)
                    (when (and (= i 2) (= j 2))
                      (return-from outer "stopped!")))))
; 输出: (1,1) (1,2) (1,3) (2,1) (2,2) ，返回 "stopped!"

;;; ========== TAGBODY / GO：低级跳转（慎用） ==========

;; ⚠️ 重要陷阱：TAGBODY 中的标签不是变量，是代码标签
;; 直接使用未声明的变量会报错，但 TAGBODY 的 GO 标签不是变量！

;; ⚠️ 注意：在 TAGBODY 中直接引用未声明的变量（如误用标签名）会报错：
;; "The variable LOOP-TOP is unbound"
;; 确保 GO 的目标是同一 TAGBODY 中的标签，而非变量名

(let ((i 0))
  (tagbody
   loop-top                     ; 标签（不是变量，是跳转目标）
    (format t "i=~a~%" i)
    (incf i)
    (when (< i 3) (go loop-top))  ; GO：跳转到标签（类似 goto）
   loop-end))                    ; 另一个标签
; 输出: i=0  i=1  i=2
```

## 5.2 结构体

```lisp
;;; ============================================================
;;; 结构体（Structure）——数据的命名聚合
;;; ============================================================

;;; ========== DEFSTRUCT：定义结构体 ==========

;; 基本用法
(defstruct point
  ;; 自动生成：
  ;; 构造函数 MAKE-POINT
  ;; 谓词     POINT-P
  ;; 访问器   POINT-X、POINT-Y
  ;; 复制函数 COPY-POINT
  x    ; 槽 X，默认初始值为 NIL
  y)   ; 槽 Y，默认初始值为 NIL

(defparameter *p* (make-point :x 3 :y 4))   ; 使用关键字参数构造
(point-x *p*)     ; => 3   （访问器函数）
(point-y *p*)     ; => 4
(point-p *p*)     ; => T   （谓词：是否为 POINT 结构体）

;; 修改槽（SETF + 访问器）
(setf (point-x *p*) 10)
(point-x *p*)     ; => 10

;; COPY-POINT：浅复制结构体
(copy-point *p*)  ; => 一个新的 POINT，槽值相同

;;; ========== 带默认值和类型的结构体 ==========

(defstruct (person
            (:constructor make-person)          ; 自定义构造函数名
            (:print-function print-person))     ; 自定义打印函数
  (name "Unknown" :type string)     ; NAME 槽，默认 "Unknown"，类型 STRING
  (age 0 :type (integer 0 150))     ; AGE 槽，默认 0，类型 0-150 的整数
  (active T :type boolean))         ; ACTIVE 槽

;; 自定义打印函数（让结构体打印更友好）
(defun print-person (person stream depth)
  ;; PERSON：结构体对象
  ;; STREAM：输出流
  ;; DEPTH：打印深度（用于嵌套打印控制）
  (declare (ignore depth))   ; DECLARE IGNORE：声明不使用该参数（消除警告）
  (format stream "#<PERSON ~a, age ~a>"
          (person-name person)
          (person-age person)))

(make-person :name "Alice" :age 30)
; 打印: #<PERSON Alice, age 30>

;;; ========== 结构体继承 ==========

;; :INCLUDE 实现继承（单继承）
(defstruct point3d
  (:include point)           ; 继承 POINT 的所有槽（X 和 Y）
  (z 0))                     ; 添加新槽 Z

(defparameter *p3d* (make-point3d :x 1 :y 2 :z 3))
(point3d-x *p3d*)   ; => 1   （继承的访问器仍然有效）
(point-x *p3d*)     ; => 1   （父类访问器也有效）
(point3d-z *p3d*)   ; => 3
(point-p *p3d*)     ; => T   （point3d 也是 point 的实例）
(point3d-p *p3d*)   ; => T

;;; ========== DEFSTRUCT 选项详解 ==========

(defstruct (rectangle
            (:constructor make-rect (width height))  ; 位置参数构造函数
            (:conc-name rect-)                        ; 访问器前缀（默认是结构名-）
            (:copier copy-rect)                       ; 复制函数名
            (:predicate rectangle-p)                  ; 谓词名
            (:type list))                             ; 底层存储类型（list/vector）
  (width 0 :type number :read-only t)   ; :READ-ONLY T：只读槽（无 SETF）
  (height 0 :type number :read-only t))

(make-rect 10 20)     ; 使用位置参数构造
(rect-width (make-rect 10 20))   ; => 10  （前缀是 rect-）
```

## 5.3 闭包

```lisp
;;; ============================================================
;;; 闭包（Closure）——捕获词法环境的函数
;;; 闭包是函数式编程的核心特性之一
;;; ============================================================

;; 闭包 = 函数 + 其定义时的词法环境（自由变量的绑定）
;; 自由变量：在函数体内使用，但不在参数列表中声明的变量

;;; ========== 基本闭包 ==========

;; MAKE-COUNTER：返回一个闭包，每次调用递增计数器
(defun make-counter ()
  (let ((count 0))          ; COUNT 是词法变量，闭包将捕获它
    (lambda ()
      (incf count)          ; 闭包捕获并修改 COUNT
      count)))              ; 返回当前值

(defparameter *counter1* (make-counter))
(defparameter *counter2* (make-counter))   ; 独立的计数器！

(funcall *counter1*)   ; => 1
(funcall *counter1*)   ; => 2
(funcall *counter1*)   ; => 3
(funcall *counter2*)   ; => 1  ← 独立的 COUNT，互不影响！

;;; ========== 共享状态的多个闭包 ==========

;; 返回多个共享同一个 COUNT 的函数
(defun make-counter-pair ()
  (let ((count 0))                     ; 共享的词法变量
    (values
     (lambda () (incf count))          ; 递增函数
     (lambda () (decf count))          ; 递减函数
     (lambda () count))))              ; 读取函数

(multiple-value-bind (inc dec get)
    (make-counter-pair)
  (funcall inc)    ; => 1
  (funcall inc)    ; => 2
  (funcall dec)    ; => 1  （与 inc 共享同一个 count）
  (funcall get))   ; => 1

;;; ========== 闭包作为对象（消息传递风格） ==========

(defun make-account (initial-balance)
  "创建一个银行账户对象（用闭包实现）"
  (let ((balance initial-balance))   ; 私有状态
    (labels
        ((deposit (amount)
           (incf balance amount)
           balance)
         (withdraw (amount)
           (if (>= balance amount)
               (progn (decf balance amount) balance)
               (error "Insufficient funds")))
         (get-balance ()
           balance)
         (dispatch (message &rest args)  ; 消息分发函数
           (case message
             (:deposit  (apply #'deposit args))
             (:withdraw (apply #'withdraw args))
             (:balance  (get-balance))
             (otherwise (error "Unknown message: ~a" message)))))
      #'dispatch)))    ; 返回 dispatch 闭包

(defparameter *acc* (make-account 100))
(funcall *acc* :deposit 50)     ; => 150
(funcall *acc* :withdraw 30)    ; => 120
(funcall *acc* :balance)        ; => 120

;;; ========== 闭包的惰性求值（Memoization） ==========

;; MEMOIZE：创建记忆化版本的函数（缓存已计算的结果）
(defun memoize (fn)
  "返回 FN 的记忆化版本。"
  (let ((cache (make-hash-table :test #'equal)))
    ;; MAKE-HASH-TABLE：创建哈希表，:TEST 指定键的比较方式
    (lambda (&rest args)
      (let ((cached (gethash args cache)))  ; GETHASH：查找哈希表
        (if cached
            cached
            (let ((result (apply fn args)))
              (setf (gethash args cache) result)  ; 存入缓存
              result))))))

;; 对斐波那契函数记忆化
(defparameter *memo-fib*
  (memoize (lambda (n)
             (if (<= n 1)
                 n
                 (+ (funcall *memo-fib* (- n 1))
                    (funcall *memo-fib* (- n 2)))))))

(funcall *memo-fib* 30)   ; 第一次计算
(funcall *memo-fib* 30)   ; 立即从缓存返回

;;; ========== ADDER 经典示例 ==========

(defun make-adder (n)
  "返回一个将参数加 N 的函数。"
  (lambda (x) (+ x n)))   ; N 被闭包捕获

(funcall (make-adder 5) 3)    ; => 8
(funcall (make-adder 10) 3)   ; => 13

(mapcar (make-adder 100) '(1 2 3))   ; => (101 102 103)
```

## 5.4 宏

```lisp
;;; ============================================================
;;; 宏（Macro）——代码转换代码的元编程工具
;;; 宏在编译时展开，操作的是代码的"形状"而非运行时的值
;;; ============================================================

;;; ========== 为什么需要宏？ ==========

;; 函数在调用前先求值所有参数
;; 宏在展开时接收的是未求值的代码本身（S-表达式）
;; 这使得宏可以：控制求值时机、创建新语法形式、生成样板代码

;;; ========== DEFMACRO：定义宏 ==========

;; 一个简单的 SWAP! 宏：交换两个变量的值
;; 如果用函数实现：(defun swap (a b) ...) 是不可能真正交换变量的！
;; 但宏可以！
(defmacro swap! (a b)
  "交换变量 A 和 B 的值。"
  ;; 反引号 ` 创建"准引用"模板（大部分内容被引用，不求值）
  ;; 逗号 , 在反引号内表示"插值"（对后面的表达式求值并插入）
  `(let ((temp ,a))   ; ,A 展开为传入的第一个参数（代码）
     (setf ,a ,b)     ; ,B 展开为传入的第二个参数
     (setf ,b temp)))

;; 验证宏展开（MACROEXPAND-1 是宏调试的关键工具！）
(macroexpand-1 '(swap! x y))
; => (LET ((TEMP X))
;      (SETF X Y)
;      (SETF Y TEMP))
; ← 这就是宏展开后的真实代码！

;; 使用宏
(let ((a 1) (b 2))
  (swap! a b)
  (list a b))    ; => (2 1)

;;; ========== 反引号详解 ==========

;; ` （反引号）：类似 QUOTE，但允许内部的 , 和 ,@ 求值
(let ((x 42) (lst '(1 2 3)))
  `(the value is ,x)           ; => (THE VALUE IS 42)   ← , 插入 x 的值
  `(before ,@lst after)        ; => (BEFORE 1 2 3 AFTER) ← ,@ 展开并插入列表
  `(nested ,(+ 1 2) end)       ; => (NESTED 3 END)
)

;; ,@ （逗号-@）：展开拼接（Splicing）
;; 将列表的元素插入当前位置（而非将列表作为整体插入）
`(a ,@'(b c d) e)    ; => (A B C D E)    （B C D 被拼接进去）
`(a ,'(b c d) e)     ; => (A (B C D) E)  （(B C D) 作为整体插入）

;;; ========== GENSYM：避免变量捕获 ==========

;; 宏展开时引入的变量名可能与用户代码的变量名冲突！
;; 这是"卫生宏"问题（Hygiene Problem）

;; ⚠️ 危险的宏（TEMP 可能捕获用户的 TEMP 变量）：
(defmacro bad-swap! (a b)
  `(let ((temp ,a))   ; 如果用户代码也有 TEMP 变量，就会冲突！
     (setf ,a ,b)
     (setf ,b temp)))

;; ✅ 安全的宏（使用 GENSYM 生成唯一变量名）：
(defmacro safe-swap! (a b)
  (let ((temp (gensym "TEMP-")))   ; 在宏展开时（编译时）生成唯一符号
    ;; TEMP 现在是 #:TEMP-1234 这样的唯一符号，不会冲突
    `(let ((,temp ,a))   ; ,TEMP 插入唯一符号
       (setf ,a ,b)
       (setf ,b ,temp))))

(macroexpand-1 '(safe-swap! x y))
; => (LET ((#:TEMP-1234 X))
;      (SETF X Y)
;      (SETF Y #:TEMP-1234))

;;; ========== 宏的实际应用 ==========

;; WHILE 循环宏（CL 没有内置 while，用宏实现）
(defmacro while (condition &body body)
  ;; &BODY：类似 &REST，但在宏中表示"函数体"，可以被格式化为代码块
  ;; CONDITION：循环条件（不被求值，而是被放入展开代码中）
  `(loop
     (unless ,condition (return))  ; 条件为假时退出
     ,@body))                      ; ,@ 展开 BODY（代码块）

(macroexpand-1 '(while (< i 5) (print i) (incf i)))
; => (LOOP (UNLESS (< I 5) (RETURN)) (PRINT I) (INCF I))

(let ((i 0))
  (while (< i 5)
    (print i)
    (incf i)))
; 输出: 0 1 2 3 4

;; WITH-RESOURCE 宏（确保资源被释放，类似 Python 的 with）
(defmacro with-resource ((name create-form) &body body)
  "创建资源 NAME，执行 BODY，然后释放资源。"
  (let ((result-sym (gensym "RESULT-")))
    `(let ((,name ,create-form))     ; 创建资源并绑定到 NAME
       (unwind-protect               ; UNWIND-PROTECT：确保清理代码总是执行
           (progn ,@body)            ; 执行主体代码
         (cleanup ,name)))))         ; 清理资源（无论是否发生错误）

;; DEFINE-CONDITION-HANDLER 宏（简化条件处理）
;; 见 5.6 节

;;; ========== MACROEXPAND 调试工具 ==========

;; MACROEXPAND-1：展开一层宏（最常用）
(macroexpand-1 '(when T (print "yes")))
; => (IF T (PROGN (PRINT "yes")) NIL)

;; MACROEXPAND：完全展开所有宏层
(macroexpand '(while (< i 5) (incf i)))
; 递归展开，直到没有更多宏

;; MACRO-FUNCTION：检查符号是否是宏
(macro-function 'while)   ; => 宏函数对象
(macro-function 'defun)   ; => 宏函数对象（DEFUN 本身是宏！）
```

## 5.5 条件系统

```lisp
;;; ============================================================
;;; 条件系统（Condition System）
;;; CL 的条件系统是世界上最强大的异常处理机制
;;; 它不仅能处理错误，还能在不展开调用栈的情况下"重启"
;;; ============================================================

;;; ========== 核心概念 ==========

;; 条件（Condition）：任何可信号化的情况（不仅是错误！）
;; 重启（Restart）：提供给用户/程序的恢复策略
;; 处理器（Handler）：处理条件的代码

;;; ========== DEFINE-CONDITION：定义条件类型 ==========

;; 条件类型使用 CLOS 类继承
(define-condition my-error (error)
  ;; 继承自 ERROR（ERROR 继承自 SERIOUS-CONDITION 继承自 CONDITION）
  ((message :initarg :message        ; :INITARG：构造时的关键字参数名
            :reader  error-message)) ; :READER：自动生成只读访问器
  (:report (lambda (condition stream)
             ;; :REPORT：指定如何打印条件（用于错误消息）
             (format stream "My Error: ~a"
                     (error-message condition)))))

;; 内置条件类层次（部分）：
;; CONDITION
;;   SERIOUS-CONDITION
;;     ERROR
;;       SIMPLE-ERROR        ← 最常见的错误类型
;;       FILE-ERROR
;;       TYPE-ERROR
;;       ...
;;     STORAGE-CONDITION
;;   WARNING
;;     SIMPLE-WARNING
;;   ...

;;; ========== SIGNAL / ERROR / WARN：发出条件 ==========

;; SIGNAL：发出条件（不一定是错误，若无处理器则继续）
(signal 'my-error :message "Something happened")

;; ERROR：发出错误条件（若无处理器，进入调试器）
(error "Something went wrong: ~a" 42)           ; 简单字符串错误
(error 'my-error :message "Custom error")       ; 使用条件类型

;; WARN：发出警告（默认打印到 *ERROR-OUTPUT*，不中断执行）
(warn "This is a warning: ~a" "be careful")

;;; ========== HANDLER-CASE：类似 try-catch ==========

;; 语法：(handler-case 受保护表达式 (条件类型 (var) 处理代码...)...)
;; ▶ 若发生指定类型的条件，展开调用栈，执行处理代码
;; ▶ 类似 Java/Python 的 try-catch

(handler-case
    (error 'my-error :message "test error")  ; 受保护代码
  (my-error (e)                               ; 捕获 MY-ERROR 类型
    (format t "Caught: ~a~%" (error-message e)))
  (error (e)                                  ; 捕获所有 ERROR
    (format t "Unknown error: ~a~%" e)))
; 输出: Caught: test error

;; 带 :NO-ERROR 子句（类似 try-else）
(handler-case
    (+ 1 2)             ; 没有错误
  (error (e)
    (format t "Error: ~a" e))
  (:no-error (result)   ; 没有错误时执行
    (format t "Result: ~a~%" result)))
; 输出: Result: 3

;;; ========== HANDLER-BIND：不展开调用栈的处理器 ==========

;; HANDLER-BIND 的处理器在发出条件时立即执行
;; 但调用栈没有被展开！这是 CL 条件系统最独特的特性
;; 处理器可以调用 INVOKE-RESTART 来选择恢复策略

(handler-bind
    ((my-error (lambda (e)
                 ;; 此处调用栈仍然完整！
                 (format t "Handling: ~a~%" (error-message e))
                 ;; 如果不 INVOKE-RESTART 也不 RETURN，条件继续传播
                 )))
  (error 'my-error :message "test"))

;;; ========== RESTART-CASE：提供重启策略 ==========

;; 重启（Restart）是在条件发出时提供的"恢复选项"
;; 这是 CL 条件系统区别于其他语言的核心特性！

(defun parse-integer-safe (string)
  "安全地解析整数，提供重启选项。"
  (restart-case
      (parse-integer string)    ; 可能发出 ERROR 条件
    (use-default ()             ; 定义重启：USE-DEFAULT
      :report "使用默认值 0"    ; :REPORT：重启的描述（调试器中显示）
      0)                        ; 重启时返回 0
    (use-value (new-val)        ; 定义重启：USE-VALUE（接受参数）
      :report "提供新值"
      :interactive (lambda ()   ; :INTERACTIVE：交互式获取参数
                     (list (read)))
      new-val)))

;; 通过 HANDLER-BIND + INVOKE-RESTART 使用重启：
(handler-bind
    ((error (lambda (e)
              (declare (ignore e))
              (invoke-restart 'use-default))))   ; 调用 USE-DEFAULT 重启
  (parse-integer-safe "not-a-number"))
; => 0  （使用了默认值，没有进入调试器）

;;; ========== UNWIND-PROTECT：确保清理代码执行 ==========

;; 类似 Java 的 finally，无论是否发生错误都执行清理代码
;; 语法：(unwind-protect 受保护表达式 清理代码...)

(let ((resource "opened"))
  (unwind-protect
      (progn
        (format t "Using resource: ~a~%" resource)
        (error "Something went wrong!"))     ; 发生错误！
    ;; 清理代码：无论如何都会执行
    (format t "Cleaning up: ~a~%" resource)
    (setf resource "closed")))
; 输出: Using resource: opened
;        Cleaning up: opened
; 然后错误被重新发出

;;; ========== IGNORE-ERRORS：忽略错误 ==========

;; 捕获所有 ERROR，发生错误时返回 NIL 和条件对象
(ignore-errors
  (+ 1 "not a number"))    ; => NIL, #<TYPE-ERROR ...>

(multiple-value-bind (result error)
    (ignore-errors (+ 1 2))
  (if error
      (format t "Error: ~a~%" error)
      (format t "Result: ~a~%" result)))
; 输出: Result: 3
```

## 5.6 文件 I/O

```lisp
;;; ============================================================
;;; 文件 I/O —— 读写文件与流操作
;;; ============================================================

;;; ========== 写入文件 ==========

;; OPEN：打开文件流（底层接口）
;; :DIRECTION：:INPUT（读）:OUTPUT（写）:IO（读写）:PROBE（探测）
;; :IF-EXISTS：文件已存在时：:SUPERSEDE（覆盖）:APPEND（追加）:ERROR（报错）
;; :IF-DOES-NOT-EXIST：文件不存在时：:CREATE（创建）:ERROR（报错）NIL（返回NIL）

(let ((stream (open "/tmp/test.txt"
                    :direction :output
                    :if-exists :supersede      ; 覆盖已存在的文件
                    :if-does-not-exist :create  ; 不存在则创建
                    :external-format :utf-8)))  ; 字符编码
  (format stream "Hello, File!~%")    ; 向流写入
  (write-line "Second line" stream)   ; WRITE-LINE：写一行并换行
  (close stream))                     ; ⚠️ 必须关闭流！

;; ⚠️ 陷阱：如果忘记 CLOSE，文件可能未被完全写入（缓冲区未刷新）

;; WITH-OPEN-FILE：推荐方式！自动关闭文件（即使发生错误）
;; 等同于 Python 的 with open(...) as f:
(with-open-file (stream "/tmp/test.txt"
                 :direction :output
                 :if-exists :supersede)
  ;; STREAM 在此作用域内有效，退出后自动关闭
  (format stream "Line 1~%")
  (format stream "Line 2~%")
  (format stream "Line 3~%"))

;; 追加写入
(with-open-file (stream "/tmp/test.txt"
                 :direction :output
                 :if-exists :append)
  (format stream "Appended line~%"))

;;; ========== 读取文件 ==========

;; 按行读取
(with-open-file (stream "/tmp/test.txt"
                 :direction :input)
  (loop for line = (read-line stream nil nil)
        ;; READ-LINE：读取一行，返回字符串（去掉换行符）
        ;; 第二个 NIL：EOF 时不发出错误
        ;; 第三个 NIL：EOF 时返回 NIL（而非信号化 EOF-ERROR）
        while line             ; WHILE：LINE 为 NIL（EOF）时停止
        do (format t "读到: ~a~%" line)))

;; READ-LINE 的完整签名：
;; (read-line stream eof-error-p eof-value recursive-p)

;; 读取整个文件为字符串
(defun read-file-to-string (filename)
  "将整个文件读取为一个字符串。"
  (with-open-file (stream filename :direction :input)
    (let ((contents (make-string (file-length stream))))
      ;; MAKE-STRING：创建指定长度的字符串
      ;; FILE-LENGTH：返回文件字节数（适用于二进制文件）
      (read-sequence contents stream)  ; READ-SEQUENCE：批量读取到序列
      contents)))

;; 按 Lisp 对象读取（READ 函数）
;; READ 是 Lisp 读取器，可以读取任何 Lisp S-表达式
(with-open-file (stream "/tmp/data.lisp"
                 :direction :input)
  (let ((data (read stream nil :eof)))  ; 读取一个 Lisp 对象，EOF 返回 :EOF
    (print data)))

;;; ========== 写入 Lisp 对象 ==========

;; 用 WRITE/PRINT 写入可被 READ 读取的 Lisp 数据
(with-open-file (stream "/tmp/data.lisp"
                 :direction :output
                 :if-exists :supersede)
  (write '(1 2 3 :name "Alice") :stream stream)  ; WRITE 到指定流
  (terpri stream))                                ; 换行

;;; ========== 字符串流（内存中的流） ==========

;; MAKE-STRING-OUTPUT-STREAM：创建写入字符串的流
(let ((stream (make-string-output-stream)))
  (format stream "Hello, ~a!" "World")
  (format stream " Count: ~d" 42)
  (get-output-stream-string stream))  ; 获取流中积累的字符串
; => "Hello, World! Count: 42"

;; WITH-OUTPUT-TO-STRING：更简洁的方式
(with-output-to-string (stream)
  (format stream "Pi is approximately ~,4f" pi))
; => "Pi is approximately 3.1416"

;; MAKE-STRING-INPUT-STREAM：从字符串创建输入流
(let ((stream (make-string-input-stream "(1 2 3)")))
  (read stream))   ; => (1 2 3)

;; WITH-INPUT-FROM-STRING：从字符串读取
(with-input-from-string (stream "(+ 1 2)")
  (eval (read stream)))   ; => 3  （读取并求值！）

;;; ========== 路径名（Pathname）==========

;; PATHNAME：Lisp 的跨平台路径表示
(make-pathname :directory '(:absolute "tmp")
               :name "test"
               :type "txt")
; => #P"/tmp/test.txt"

;; 路径操作
(pathname-name #P"/tmp/test.txt")      ; => "test"
(pathname-type #P"/tmp/test.txt")      ; => "txt"
(pathname-directory #P"/tmp/test.txt") ; => (:ABSOLUTE "tmp")

;; MERGE-PATHNAMES：合并路径
(merge-pathnames "data.txt" "/home/user/")  ; => #P"/home/user/data.txt"

;; PROBE-FILE：检查文件是否存在（存在返回路径，不存在返回 NIL）
(probe-file "/tmp/test.txt")    ; => #P"/tmp/test.txt" 或 NIL

;; DIRECTORY：列出目录内容
(directory "/tmp/*.txt")   ; => 匹配文件的路径名列表

;;; ========== 二进制 I/O ==========

;; :ELEMENT-TYPE '(UNSIGNED-BYTE 8)：以字节模式打开
(with-open-file (stream "/tmp/binary.bin"
                 :direction :output
                 :element-type '(unsigned-byte 8)   ; 每次读写 1 字节
                 :if-exists :supersede)
  (write-byte 72 stream)   ; WRITE-BYTE：写入一个字节
  (write-byte 101 stream)
  (write-byte 108 stream))

(with-open-file (stream "/tmp/binary.bin"
                 :direction :input
                 :element-type '(unsigned-byte 8))
  (loop for byte = (read-byte stream nil nil)
        while byte
        collect byte))
; => (72 101 108)

;;; ========== 哈希表（附录） ==========

;; 哈希表是 CL 的内置数据结构，常与文件操作配合使用

;; MAKE-HASH-TABLE：创建哈希表
(defparameter *ht*
  (make-hash-table :test #'equal   ; 使用 EQUAL 比较键（字符串键需要）
                   :size 100))     ; 初始容量（提示，会自动扩展）

;; SETF + GETHASH：存入键值对
(setf (gethash "name" *ht*) "Alice")
(setf (gethash "age" *ht*) 30)

;; GETHASH：查找（返回值和是否找到两个值）
(gethash "name" *ht*)           ; => "Alice", T
(gethash "unknown" *ht*)        ; => NIL, NIL
(gethash "unknown" *ht* "default")  ; => "default", NIL  （带默认值）

;; REMHASH：删除键
(remhash "age" *ht*)            ; => T（成功删除）

;; MAPHASH：遍历哈希表
(maphash (lambda (key value)
           (format t "~a → ~a~%" key value))
         *ht*)

;; HASH-TABLE-COUNT：当前键值对数量
(hash-table-count *ht*)
```

---

# 附录 A：完整示例程序

```lisp
;;; ============================================================
;;; 综合示例：学生成绩管理系统
;;; 整合了本教程的大部分知识点
;;; ============================================================

;;; --- 数据结构 ---
(defstruct student
  (name "" :type string)
  (id   0  :type integer)
  (grades '() :type list))   ; 成绩列表

;;; --- 全局数据库 ---
(defparameter *student-db* (make-hash-table :test #'equal))

;;; --- 错误条件 ---
(define-condition student-not-found (error)
  ((student-id :initarg :id :reader error-student-id))
  (:report (lambda (c s)
             (format s "学生 ID ~a 不存在" (error-student-id c)))))

;;; --- 业务函数 ---
(defun add-student (name id)
  "添加学生到数据库。"
  (setf (gethash id *student-db*)
        (make-student :name name :id id))
  (format t "✓ 已添加学生: ~a (ID: ~a)~%" name id))

(defun get-student (id)
  "根据 ID 获取学生，找不到则发出条件。"
  (or (gethash id *student-db*)
      (error 'student-not-found :id id)))

(defun add-grade (student-id grade)
  "为学生添加一个成绩。"
  (let ((student (get-student student-id)))
    (push grade (student-grades student))
    (format t "✓ 为 ~a 添加成绩: ~a~%" (student-name student) grade)))

(defun calculate-average (grades)
  "计算平均分。"
  (if (null grades)
      0
      (/ (reduce #'+ grades) (length grades))))

(defun grade-to-letter (avg)
  "将平均分转换为等级。"
  (cond
    ((>= avg 90) "A")
    ((>= avg 80) "B")
    ((>= avg 70) "C")
    ((>= avg 60) "D")
    (T           "F")))

(defun print-report (student-id)
  "打印学生成绩报告。"
  (handler-case
      (let* ((student (get-student student-id))
             (grades (student-grades student))
             (avg    (calculate-average grades)))
        (format t "~%=== 成绩报告 ===~%")
        (format t "姓名: ~a (ID: ~a)~%" (student-name student) student-id)
        (format t "成绩: ~{~a~^, ~}~%" grades)   ; ~{~} 迭代列表
        (format t "平均: ~,1f (~a)~%"
                 (float avg) (grade-to-letter avg)))
    (student-not-found (e)
      (format t "错误: ~a~%" e))))

;;; --- 测试运行 ---
(add-student "张三" 1001)
(add-student "李四" 1002)

(add-grade 1001 95)
(add-grade 1001 87)
(add-grade 1001 92)
(add-grade 1002 78)
(add-grade 1002 65)

(print-report 1001)
(print-report 1002)
(print-report 9999)   ; 测试错误处理
```

---

# 附录 B：常用函数速查表

| 类别 | 函数/宏 | 说明 |
|------|---------|------|
| **输出** | `format`, `print`, `princ`, `prin1` | 格式化/打印输出 |
| **变量** | `defvar`, `defparameter`, `let`, `let*`, `setf` | 变量声明与赋值 |
| **列表** | `car`, `cdr`, `cons`, `list`, `append`, `mapcar` | 列表操作 |
| **条件** | `if`, `when`, `unless`, `cond`, `case` | 条件分支 |
| **循环** | `loop`, `dotimes`, `dolist`, `do` | 迭代 |
| **函数** | `defun`, `lambda`, `funcall`, `apply` | 函数定义与调用 |
| **类型** | `typep`, `type-of`, `coerce` | 类型检查与转换 |
| **相等** | `eq`, `eql`, `equal`, `equalp` | 相等比较 |
| **错误** | `error`, `handler-case`, `unwind-protect` | 错误处理 |
| **文件** | `with-open-file`, `read-line`, `format stream` | 文件 I/O |
| **宏** | `defmacro`, `macroexpand-1`, `` ` ``, `,`, `,@` | 宏系统 |

---

# 附录 C：学习资源

- **书籍**
  - *Practical Common Lisp* (Peter Seibel) — 最佳入门书，有免费在线版
  - *On Lisp* (Paul Graham) — 宏的圣经，进阶必读
  - *Let Over Lambda* (Doug Hoyte) — 深度宏技巧
  - *ANSI Common Lisp* (Paul Graham) — 经典教材
  - *The Common Lisp Cookbook* — 实用食谱集合

- **参考**
  - [CLHS (Common Lisp HyperSpec)](http://www.lispworks.com/documentation/HyperSpec/Front/) — 官方标准文档
  - [cl-cookbook.github.io](https://cl-cookbook.github.io) — 在线食谱

- **社区**
  - [r/lisp](https://reddit.com/r/lisp)
  - [lisp-lang.org](https://lisp-lang.org)
