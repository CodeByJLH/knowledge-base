;;;; ============================================================
;;;; 学习目标: 掌握 Common Lisp 的条件系统 (Condition System)
;;;; 修复: 避免使用内置函数名 denominator，改用 div-err-val
;;;; ============================================================

;;; 1. 定义一个自定义错误 (Condition), 必须继承自 error 或 warning
(define-condition division-by-zero-error (error)
  ;; 槽位名: invalid-denominator
  ;; 读取器: div-err-val (这里改名了, 避开系统内置的 denominator)
  ((invalid-denominator :initarg :denominator :reader div-err-val))
  (:report (lambda (condition stream)
             (format stream "错误: 尝试除以 ~D, 这是不合法的!" 
                     (div-err-val condition)))))

;;; 2. 编写带有"重启点"的核心函数
(defun safe-division (numerator denominator)
  ;; restart-case 是"提供方案"的容器, 必须包围在可能出错的代码外面
  (restart-case
      (if (= denominator 0)
          ;; 触发错误, error: 触发错误后, 程序会停在当前行, 进入调试模式
          (error 'division-by-zero-error :denominator denominator)
          (/ numerator denominator))
    
    ;; 重启点 A: 返回固定值. report: 这是一个字符串或函数，用来在调试菜单里给人看的
    (return-zero ()
      :report "返回 0 作为计算结果并继续。"
      0)

    ;; 重启点 B: 使用新值
    (use-value (new-value)
      :report "使用你提供的新分母重新计算。"
      ;; 递归调用, 尝试用新分母计算
      (safe-division numerator new-value))

    ;; 重启点 C: 忽略
    (ignore-error ()
      :report "忽略此错误，返回字符串 'ERROR'"
      "ERROR")))

;;; 3. 自动处理器演示
(defun test-auto-fix ()
  (format t "~%[系统信息] 开始执行计算测试...~%")
  
  ;; handler-bind 在错误发生时, 堆栈还未崩塌时介入, 它接收的是函数, 在错误点现场执行
  (handler-bind 
      ((division-by-zero-error 
        #'(lambda (c)
            (format t "[自动化处理] 捕获到错误: 除数为 ~D~%" (div-err-val c))
            (format t "[自动化处理] 正在尝试调用 'use-value 重启点, 分母设为 2...~%")
            ;; 执行重启方案, 后面接重启点的名字
            (invoke-restart 'use-value 2))))
            
    (let ((result (safe-division 10 0)))
      (format t "[最终结果] 计算完毕，结果是: ~A~%" result))))

;; --- 执行脚本 ---
(test-auto-fix)