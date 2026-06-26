;; 如果没有 &key, Lisp 默认使用位置参数。这意味着你必须严格按照顺序传参
;; 使用&key, 不想要的参数, 直接不写就行, 不需要传 nil 占位
(defun make-coffee (&key sugar milk)
  "制作咖啡。使用关键字参数让调用更清楚。"
  (if sugar
      (format t "加了糖的咖啡~%")
      (format t "苦涩的原味咖啡~%"))
  (if milk
      (format t "加了奶, 口感丝滑~%")
      (format t "没加奶, 纯黑咖啡~%")))

;; 冒号 : 开头的单词就是关键字。
;; 它的特点: 写出来是什么, 它就代表什么。 不需要定义, 不需要单引号
;; 关键字(:Keyword)是常量, 它们的值就是它们自己，你没法把别的数据存进去
(make-coffee :sugar t :milk t)   ; 糖和奶都要
(make-coffee :milk t :sugar nil) ; 先说奶也行，顺序不重要