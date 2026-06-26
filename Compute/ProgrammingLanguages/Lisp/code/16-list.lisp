;; cons 是一个严格接收且仅接收 2 个参数的函数
(format t "列表 A: ~A~%" (cons 1 2))

(format t "[创建列表]~%")
;; 使用 list 函数创建列表.
(format t "列表 A: ~A~%" (list 1 2 3))
;; 使用单引号 ' 创建列表 (这是最常用的方式).
(format t "列表 B: ~A~%" '(1 2 3))
;; 列表可以包含不同类型的数据.
(format t "混合列表: ~A~%" (list 1 "hello" t nil))

(format t "~%[基础访问]~%")
;; 列表的使用, Lisp 使用 car 获取头部, cdr 获取剩余部分, 现代用法中, 我们也常用 first 和 rest
(defvar *my-list* '(苹果 拔丝地瓜 奶油蛋糕))
;; 获取第一个元素 (Head).
(format t "第一个元素: ~A~%" (car *my-list*))
;; 获取除第一个以外的剩余部分 (Tail).
(format t "剩余部分: ~A~%" (cdr *my-list*))
;; 获取第二个元素 (常用的快捷函数).
(format t "第二个元素: ~A~%" (second *my-list*))
;; 获取最后一个单元, 注意 last 默认返回的是最后一个 Cons 单元（即一个只包含最后一个元素的列表），而不是元素本身
(format t "最后一个单元: ~A~%" (last *my-list*))
(format t "最后一个元素: ~A~%" (car (last *my-list*)))

(format t "~%[序数访问函数]~%")
;; Common Lisp 定义了从第一到第十的直接访问函数，这比多次嵌套 cdr 要直观得多
(defvar *nums* '(第一 第二 第三 第四 第五 第六 第七 第八 第九 第十))
(format t "第一个: ~A~%" (first *nums*))
(format t "第二个: ~A~%" (second *nums*))
(format t "第三个: ~A~%" (third *nums*))
;;; 依此类推, 直到 (tenth *nums*)
(format t "第十个: ~A~%" (tenth *nums*))

(format t "~%[索引访问]~%")
;; 通用索引访问
(defvar *my-list* '(a b c d e))
;; 获取索引为 2 的元素 (即第三个元素).
(format t "索引 2 的元素是: ~A~%" (nth 2 *my-list*))
;; 配合 nthcdr 获取从第 n 个开始的剩余列表.
(format t "从索引 2 开始的后缀: ~A~%" (nthcdr 2 *my-list*))

(format t "~%[嵌套访问]~%")
(defvar *nested* '((1 2) (3 4) (5 6)))
;; cadr = (car (cdr x)) -> 获取第二个子列表.
(format t "第二个子列表: ~A~%" (cadr *nested*))
;; caar = (car (car x)) -> 获取第一个子列表的第一个元素.
(format t "第一个子列表的首元素: ~A~%" (caar *nested*))
;; cadadr = (car (cdr (car (cdr x)))) -> 甚至可以更复杂!
(format t "第二个子列表的第二个元素: ~A~%" (cadadr *nested*))

(format t "~%[构造与合并]~%")
;; 构造与合并
;; cons: 把一个元素加到列表开头.
(format t "插入后: ~A~%" (cons '橙子 '(香蕉 葡萄)))
;; append: 把两个列表合并成一个新列表.
(format t "合并后: ~A~%" (append '(1 2) '(3 4)))

(format t "~%[基本属性]~%")
;; 基本属性
(defvar empty-list '())
;; 检查是否为空 (NIL).
(format t "是否为空?: ~A~%" (if (null empty-list) "是的" "不是"))
;; 获取列表长度.
(format t "长度是: ~D~%" (length '(a b c d)))
;; 检查某个元素是否在列表中.
(format t "存在 'a' 吗?: ~A~%" (if (member 'a '(a b c)) "存在" "不存在"))

(format t "~%[列表的长度]~%")
(format t "~A~%" (length '(a b c d))) ; 返回 4
(format t "~A~%" (length '((a b) c))) ; 返回 2 (只计算顶层元素)
(format t "~A~%" (length '())) ; 返回 0

(format t "~%[nth的使用]~%")
(defvar *lst* '(apple banana cherry))
;; nth 专门用于处理由 cons 单元组成的链式列表
;; (nth 索引号 列表)
;; 访问速度取决于位置, 如果要取第 100 个元素, Lisp 必须从第 1 个开始数, 一直数到第 100 个
(nth 1 *lst*) ; 返回 BANANA