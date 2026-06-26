;; 检查是否为数字.
(format t "是数字吗?: ~A~%" (numberp 42))
;; 检查是否为字符.
(format t "是字符吗?: ~A~%" (characterp #\A))
;; 检查是否为符号.
(format t "是符号吗?: ~A~%" (symbolp 'apple))
;; 检查是否为列表 (注意: NIL 也是列表).
(format t "是列表吗?: ~A~%" (listp '(1 2)))
;; 检查是否为函数.
(format t "是函数吗?: ~A~%" (functionp #'format))

;; 如果你不想记那么多以 p 结尾的函数, 可以使用万能的 typep 函数, 它的格式是 (typep 对象 '类型名)
;; 检查是否为整数.
(format t "是整数吗?: ~A~%" (typep 100 'integer))
;; 检查是否为浮点数.
(format t "是浮点数吗?: ~A~%" (typep 3.14 'float))
;; 检查字符串.
(format t "是字符串吗?: ~A~%" (typep "hello" 'string))

;; 如果你想知道一个对象“究竟是什么”, 可以使用 type-of
(format t "10 的具体类型: ~A~%" (type-of 10))
(format t "3.14 的具体类型: ~A~%" (type-of 3.14))
(format t "'(1 2) 的具体类型: ~A~%" (type-of '(1 2)))

;; Lisp 的类型系统是层次化的, 你可以检查一个类型是否是另一个类型的“子集”
;; 检查 integer 是否是 number 的子类型, 返回两个值: 第一个是结果, 第二个是确定性.
(format t "整数属于数字吗?: ~A~%" (subtypep 'integer 'number))
;; 检查 string 是否属于 array.
(format t "字符串属于数组吗?: ~A~%" (subtypep 'string 'array))

;; 如果你需要把一种类型转换为另一种类型, 可以使用 coerce
;; 把列表转换为向量 (Vector).
(format t "列表转向量: ~A~%" (coerce '(1 2 3) 'vector))
;; 把整数转换为浮点数.
(format t "整数转浮点: ~A~%" (coerce 10 'float))
;; 把字符序列转换为字符串.
(format t "字符列表转字符串: ~A~%" (coerce '(#\L #\i #\s #\p) 'string))