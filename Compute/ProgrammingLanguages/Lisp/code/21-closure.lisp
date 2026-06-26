;; 闭包简单来说: 当一个函数被定义在一个"环境"里, 它会把那个环境"打包带走", 即使那个环境的代码已经执行完了
;; 隐藏数据: 你不想让别人直接修改 count 变量, 只能通过你提供的函数来改
;; 工厂模式: 像上面的 make-counter, 可以批量生产功能相似但数据独立的函数
;; 回调函数: 在处理异步操作或事件(如按钮点击)时, 让函数记住点击发生时的上下文
(defun make-counter ()
  (let ((count 0)) ; count 被包裹在内部环境里
    #'(lambda ()
        (setf count (+ count 1)) ; 这个匿名函数"记住"了 count
        count)))

;; 使用它: 
(defvar *c1* (make-counter)) ; 创建第一个计数器
(defvar *c2* (make-counter)) ; 创建第二个计数器

;; 在 Common Lisp 中，如果一个变量里存的是函数（比如闭包），你不能直接用 (*c1*) 来调用它。
;; 你必须使用 funcall 或者 apply, 明确告诉 Lisp：“请执行这个变量里存的函数”
(format t "C1 第一次: ~D~%" (funcall *c1*)) ; 输出 1
(format t "C1 第二次: ~D~%" (funcall *c1*)) ; 输出 2
;; pply 的硬性规定: 它的最后一个参数必须是列表
(format t "C2 第一次: ~D~%" (apply *c2* nil)) ; 输出 1 (互不干扰)