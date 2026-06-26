;; 判断数值的类型与状态
;; 所有谓词函数返回 T 表示真, NIL 表示假

;; ============================================================
;; 1. 基本数值类型判断
;; ============================================================

(format t "~%[基本数值类型判断]~%")

;; numberp - 判断是否为数字(任何数字类型)
(format t "(numberp 42)        = ~A~%" (numberp 42))           ; T - 整数是数字
(format t "(numberp 3.14)      = ~A~%" (numberp 3.14))         ; T - 浮点数是数字
(format t "(numberp 1/2)       = ~A~%" (numberp 1/2))          ; T - 分数是有理数
(format t "(numberp #c(1 2))   = ~A~%" (numberp #c(1 2)))      ; T - 复数是数字
(format t "(numberp 'a)        = ~A~%" (numberp 'a))           ; NIL - 符号不是数字
(format t "(numberp '(1 2))    = ~A~%" (numberp '(1 2)))       ; NIL - 列表不是数字

;; realp - 判断是否为实数(包括整数、有理数、浮点数, 不包括复数)
(format t "~%(realp 42)         = ~A~%" (realp 42))            ; T - 整数是实数
(format t "(realp 3.14)       = ~A~%" (realp 3.14))            ; T - 浮点数是实数
(format t "(realp 1/2)        = ~A~%" (realp 1/2))             ; T - 分数是实数
(format t "(realp #c(1 2))    = ~A~%" (realp #c(1 2)))         ; NIL - 复数不是实数

;; integerp - 判断是否为整数
(format t "~%(integerp 100)     = ~A~%" (integerp 100))        ; T - 整数
(format t "(integerp 3.14)     = ~A~%" (integerp 3.14))        ; NIL - 浮点数不是整数
(format t "(integerp 5/2)      = ~A~%" (integerp 5/2))         ; NIL - 分数不是整数
(format t "(integerp -7)       = ~A~%" (integerp -7))          ; T - 负整数也是整数

;; rationalp - 判断是否为有理数(整数或分数)
(format t "~%(rationalp 42)     = ~A~%" (rationalp 42))        ; T - 整数是有理数
(format t "(rationalp 3/4)     = ~A~%" (rationalp 3/4))        ; T - 分数是有理数
(format t "(rationalp 3.14)    = ~A~%" (rationalp 3.14))       ; NIL - 浮点数不是有理数
(format t "(rationalp 1.5)     = ~A~%" (rationalp 1.5))        ; NIL - 浮点数即使能表示分数也不是有理数

;; floatp - 判断是否为浮点数
(format t "~%(floatp 3.14)      = ~A~%" (floatp 3.14))         ; T - 浮点数
(format t "(floatp 42)        = ~A~%" (floatp 42))             ; NIL - 整数不是浮点数
(format t "(floatp 1.0)       = ~A~%" (floatp 1.0))            ; T - 带小数点的数字是浮点数
(format t "(floatp 1/2)       = ~A~%" (floatp 1/2))            ; NIL - 分数不是浮点数

;; complexp - 判断是否为复数
(format t "~%(complexp #c(1 2)) = ~A~%" (complexp #c(1 2)))    ; T - 复数
(format t "(complexp 42)      = ~A~%" (complexp 42))           ; NIL - 实数不是复数
(format t "(complexp 3.14)    = ~A~%" (complexp 3.14))         ; NIL - 浮点数不是复数

;; ============================================================
;; 2. 数值状态判断(正负、零)
;; ============================================================

(format t "~%[数值状态判断]~%")

;; zerop - 判断是否等于零(包括整数零、浮点零、有理数零)
(format t "(zerop 0)  = ~A~%" (zerop 0))                        ; T - 整数零
(format t "(zerop 0.0) = ~A~%" (zerop 0.0))                     ; T - 浮点零
(format t "(zerop 0/1) = ~A~%" (zerop 0/1))                     ; T - 有理数零
(format t "(zerop 0.0001) = ~A~%" (zerop 0.0001))               ; NIL - 非零
;; SBCL 中, 1e-100 这个字面量超出了浮点数的最小可表示范围
;; (format t "(zerop 1e-100)     = ~A~%" (zerop 1e-100))       ; NIL - 非常接近零但不是零

;; plusp - 判断是否大于零(正数)
(format t "~%(plusp 42) = ~A~%" (plusp 42))            ; T - 正整数
(format t "(plusp 3.14) = ~A~%" (plusp 3.14))           ; T - 正浮点数
(format t "(plusp 1/2) = ~A~%" (plusp 1/2))            ; T - 正分数
(format t "(plusp 0)  = ~A~%" (plusp 0))              ; NIL - 零不是正数
(format t "(plusp -5) = ~A~%" (plusp -5))             ; NIL - 负数不是正数

;; minusp - 判断是否小于零(负数)
(format t "~%(minusp -42) = ~A~%" (minusp -42))          ; T - 负整数
(format t "(minusp -3.14) = ~A~%" (minusp -3.14))         ; T - 负浮点数
(format t "(minusp -1/2) = ~A~%" (minusp -1/2))          ; T - 负分数
(format t "(minusp 0) = ~A~%" (minusp 0))             ; NIL - 零不是负数
(format t "(minusp 5) = ~A~%" (minusp 5))             ; NIL - 正数不是负数

;; ============================================================
;; 3. 奇偶性判断
;; ============================================================

(format t "~%[奇偶性判断]~%")

;; oddp - 判断是否为奇数(只对整数有效)
(format t "(oddp 7) = ~A~%" (oddp 7))              ; T - 奇数
(format t "(oddp 42) = ~A~%" (oddp 42))             ; NIL - 偶数
(format t "(oddp 0) = ~A~%" (oddp 0))              ; NIL - 0是偶数
(format t "(oddp -5) = ~A~%" (oddp -5))             ; T - 负奇数也是奇数
;; (format t "(oddp 3.5)         = ~A~%" (oddp 3.5))            ; 错误！参数必须是整数

;; evenp - 判断是否为偶数(只对整数有效)
(format t "~%(evenp 8) = ~A~%" (evenp 8))             ; T - 偶数
(format t "(evenp 13) = ~A~%" (evenp 13))            ; NIL - 奇数
(format t "(evenp 0) = ~A~%" (evenp 0))             ; T - 0是偶数
(format t "(evenp -4) = ~A~%" (evenp -4))            ; T - 负偶数也是偶数

;; ============================================================
;; 4. 边界与特殊值判断
;; ============================================================

(format t "~%[边界与特殊值判断]~%")

;; 检查整数是否为定长整数(Fixnum)还是大整数(Bignum)
;; Fixnum 是平台能直接高效处理的整数, Bignum 是任意精度的大整数
(format t "(type-of 100) = ~A    (小整数 Fixnum)~%" (type-of 100))
(format t "(type-of 10000000000000) = ~A    (大整数 Bignum)~%" (type-of 10000000000000))

;; 检查浮点数的边界（使用安全的字面量）
(format t "~%浮点数边界：~%")
(let ((x 1.0d+150))  ; 使用双精度浮点数, 1e150 在安全范围内
  (format t "(<= x most-positive-double-float) = ~A    (是否不超过最大双精度浮点数)~%" 
          (<= x most-positive-double-float)))

;; ============================================================
;; 5. 数值比较与范围判断(组合使用)
;; ============================================================

(format t "~%[数值范围判断]~%")

;; 判断一个数是否在某个范围内
(defun in-range-p (x min max)
  "判断 x 是否在闭区间 [min, max] 内"
  (and (>= x min) (<= x max)))

(format t "(in-range-p 5 1 10)  = ~A    (5在1到10之间)~%" (in-range-p 5 1 10))
(format t "(in-range-p 0 1 10)  = ~A    (0不在范围内)~%" (in-range-p 0 1 10))
(format t "(in-range-p 10 1 10) = ~A    (10在闭区间内)~%" (in-range-p 10 1 10))

;; 判断是否为自然数(非负整数)
(defun natural-number-p (x)
  "判断 x 是否为自然数(大于等于0的整数)"
  (and (integerp x) (>= x 0)))

(format t "~%(natural-number-p 5) = ~A    (自然数)~%" (natural-number-p 5))
(format t "(natural-number-p 0) = ~A    (0是自然数)~%" (natural-number-p 0))
(format t "(natural-number-p -3) = ~A    (负数不是自然数)~%" (natural-number-p -3))
(format t "(natural-number-p 3.5) = ~A    (不是整数)~%" (natural-number-p 3.5))

;; 判断是否为正整数
(defun positive-integer-p (x)
  "判断 x 是否为正整数(大于0的整数)"
  (and (integerp x) (plusp x)))

(format t "~%(positive-integer-p 5) = ~A    (正整数)~%" (positive-integer-p 5))
(format t "(positive-integer-p 0) = ~A    (0不是正数)~%" (positive-integer-p 0))
(format t "(positive-integer-p -5) = ~A    (负数)~%" (positive-integer-p -5))

;; 判断数值是否为完全平方数
(defun perfect-square-p (n)
  "判断整数 n 是否为完全平方数"
  (and (integerp n) (>= n 0)
       (let ((root (isqrt n)))
         (= (* root root) n))))

(format t "~%(perfect-square-p 16) = ~A~%" (perfect-square-p 16)) ; (16 = 4²)
(format t "(perfect-square-p 15) = ~A~%" (perfect-square-p 15)) ; (不是完全平方数)
(format t "(perfect-square-p 0)  = ~A ~%" (perfect-square-p 0)) ; (0 = 0²)

;; ============================================================
;; 6. 实际应用示例
;; ============================================================

(format t "~%[实际应用示例]~%")

;; 示例1：统计列表中不同类型数字的个数
(let ((numbers '(1 2 3.14 1/2 #c(1 2) 5 6.28 2/3 -7 #c(0 1))))
  (format t "数字列表: ~A~%" numbers)
  (format t "整数个数: ~A~%" (count-if #'integerp numbers))
  (format t "浮点数个数: ~A~%" (count-if #'floatp numbers))
  (format t "有理数个数: ~A~%" (count-if #'rationalp numbers))
  (format t "复数个数: ~A~%" (count-if #'complexp numbers))
  (format t "正数个数: ~A~%" (count-if (lambda (x) (and (realp x) (plusp x))) numbers))
  (format t "负数个数: ~A~%" (count-if (lambda (x) (and (realp x) (minusp x))) numbers))
  (format t "零的个数: ~A~%" (count-if (lambda (x) (and (realp x) (zerop x))) numbers)))

;; 示例2：验证输入是否为正偶数
(defun positive-even-p (n)
  (and (integerp n) (plusp n) (evenp n)))

(format t "~%(positive-even-p 4) = ~A~%" (positive-even-p 4)) ; (4是正偶数)
(format t "(positive-even-p 5) = ~A~%" (positive-even-p 5)) ; (5不是正偶数)
(format t "(positive-even-p -2) = ~A~%" (positive-even-p -2)) ; (-2是负数)

;; 示例3：判断一个数是否为质数(简单版本)
(defun prime-p (n)
  (cond ((<= n 1) nil)
        ((= n 2) t)
        ((evenp n) nil)
        (t (do ((i 3 (+ i 2)))
               ((> i (isqrt n)) t)
             (when (zerop (mod n i))
               (return nil))))))

(format t "~%质数判断：~%")
(format t "(prime-p 17) = ~A~%" (prime-p 17)) ; (17是质数)
(format t "(prime-p 20) = ~A~%" (prime-p 20)) ; (20不是质数)
(format t "(prime-p 2)  = ~A~%" (prime-p 2)) ; (2是质数)
(format t "(prime-p 1)  = ~A~%" (prime-p 1)) ; (1不是质数)

;; 示例4：数值分类器
(defun classify-number (n)
  (cond ((not (numberp n)) "不是数字")
        ((complexp n) "复数")
        ((rationalp n) 
         (cond ((integerp n)
                (cond ((plusp n) "正整数")
                      ((minusp n) "负整数")
                      (t "零")))
               (t (cond ((plusp n) "正分数")
                        ((minusp n) "负分数")))))
        ((floatp n)
         (cond ((plusp n) "正浮点数")
               ((minusp n) "负浮点数")
               (t "零")))
        (t "未知类型")))

(format t "~%数值分类器：~%")
(format t "(classify-number 42) = ~A~%" (classify-number 42))
(format t "(classify-number -7) = ~A~%" (classify-number -7))
(format t "(classify-number 3.14) = ~A~%" (classify-number 3.14))
(format t "(classify-number -2.5) = ~A~%" (classify-number -2.5))
(format t "(classify-number 1/3) = ~A~%" (classify-number 1/3))
(format t "(classify-number -2/3) = ~A~%" (classify-number -2/3))
(format t "(classify-number #c(2 3)) = ~A~%" (classify-number #c(2 3)))
(format t "(classify-number 0) = ~A~%" (classify-number 0))
(format t "(classify-number 'a) = ~A~%" (classify-number 'a))

;; 示例5：验证输入的平方根是否为整数
(defun sqrt-is-integer-p (n)
  (and (realp n) (>= n 0)
       (let ((sqrt-n (sqrt n)))
         (if (integerp sqrt-n)
             t
             (if (floatp sqrt-n)
                 (zerop (mod n (isqrt n))))))))

(format t "~%平方根检查：~%")
(format t "(sqrt-is-integer-p 16) = ~A~% " (sqrt-is-integer-p 16)) ; (16的平方根 = 4, 是整数)
(format t "(sqrt-is-integer-p 20) = ~A~%" (sqrt-is-integer-p 20)) ; (20的平方根 ≈ 4.47, 不是整数)
(format t "(sqrt-is-integer-p 25) = ~A~%" (sqrt-is-integer-p 25)) ; (25的平方根 = 5, 是整数)