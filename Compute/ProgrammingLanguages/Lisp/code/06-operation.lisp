(format t "~%[加减乘除]~%")
;; 加
(let ((x (+ 1 2 3)))
    (format t "加法 = ~d~%" x))
;; 减
(let ((x (- 10 3 2)))
    (format t "减法 = ~d~%" x))
;; 乘
(let ((x (* 2 3 4)))
    (format t "乘法 = ~d~%" x))
;; 除
(let ((x (/ 10 3)))
    (format t "除法 = ~f~%" x))

(format t "~%[实用运算符]~%")
;; 增量
(let ((x (1+ 5)))
    (format t "增量 = ~d~%" x))
;; 减量
(let ((x (1- 5)))
    (format t "减量 = ~d~%" x))
;; 增量 (修改变量)
(let ((x 0))               ; 先初始化 x = 0
  (incf x 3)               ; x 变成 3（incf 可以直接用，不需要 setf）
  (format t "增量(修改变量) = ~d~%" x))  ; 输出：增量 = 3
;; 减量 (修改变量)
(let ((x 0))
    (decf x 3)
    (format t "减量(修改变量) = ~d~%" x))
;; 返回最大值
(let ((x (max 1 5 2)))
    (format t "最大值 = ~d~%" x))
;; 最小值
(let ((x (min 1 5 2)))
    (format t "最小值 = ~d~%" x))
;; 绝对值
(let ((x (abs -10)))
    (format t "绝对值 = ~d~%" x))
;; 随机数
(let ((x (random 10)))
    (format t "随机数 = ~d~%" x))

(format t "~%[逻辑运算符]~%")
;; and 逻辑与, 短路求值, 需全部位真
(format t "与逻辑: ~s~%" (and t nil t))
;; or 逻辑或, 短路求值, 只需有一个为真
(format t "或逻辑: ~s~%" (or nil t nil))
;; not 逻辑非, 取反
(format t "非逻辑: ~s~%" (not nil))

(format t "~%[位运算符]~%")
(format t "按位与: ~d~%" (logand 5 3)) ; 按位与 101 & 011 = 001 → 1
(format t "按位或: ~d~%" (logior 5 2)) ; 101 | 010 = 111 → 7
(format t "按位异或: ~d~%" (logxor 5 3)) ; 按位异或 → 6
(format t "按位或: ~d~%" (lognot 5)) ; 按位非
(format t "按位或: ~d~%" (ash 5 1)) ; 左移 1010 → 10