;;;; ============================================================
;;;; 学习目标: 掌握 Common Lisp 的文件读写 (File I/O)
;;;; 核心工具: with-open-file (自动管理打开与关闭)
;;;; ============================================================

#|
======================================================================
关键字与重点拆解 (Key Operations Summary)
======================================================================

| 关键字             | 用法注意                                     | 核心逻辑                                     |
| :---------------- | :------------------------------------------- | :------------------------------------------- |
| with-open-file    | 最推荐用法。它会自动调用 close                 | 相当于 Python 的 with open(...)。            |
| :direction        | :input (读), :output (写), :io (读写)         | 决定流的流向。                               |
| :if-exists        | :supersede (覆盖), :append (追加), :error  | 处理同名文件的策略。                         |
| read-line         | 第二个参数设为 nil 可防止读到末尾报错         | 按行读取文本。                               |
| read              | 它读的是 Lisp S-expression                 | 将文本直接转化为 Lisp 对象。                 |
| print / prin1     | 在存 Lisp 对象时，用这两个函数                | 保持数据的可读回性 (可以被 read 读回)。       |

----------------------------------------------------------------------
使用注意的点 (Critical Notes):
1. 路径问题: 建议学习 make-pathname 处理跨平台路径。
2. 安全隐患: 永远不要对来源不明的文件内容使用 read，防止恶意代码执行。
3. 缓冲区: with-open-file 结束时会自动刷新，手动刷新可用 finish-output。
======================================================================
|#

(defvar *filename* "test-data.txt")

;;; 1. 写入文件 (Output)
(defun test-write ()
  (format t "~%[写入] 正在准备写入文件: ~A...~%" *filename*)
  ;; with-open-file 参数列表：
  ;; stream: 流变量名 (你可以随便取，通常叫 out 或 s)
  ;; *filename*: 文件路径
  ;; :direction :output (写入模式)
  ;; :if-exists :supersede (如果文件存在，则覆盖它)
  ;; :if-does-not-exist :create (如果不存在，则创建它)
  (with-open-file (out *filename* :direction :output 
                       :if-exists :supersede 
                       :if-does-not-exist :create)
    (format out "Hello Lisp!~%")
    (format out "这是存储在文件中的第二行。~%")
    (format out "当前时间戳: 2026-04-12~%"))
  (format t "[写入] 成功！文件已关闭。~%"))

;;; 2. 读取文件 (Input)
(defun test-read ()
  (format t "~%[读取] 正在打开文件: ~A...~%" *filename*)
  ;; :direction :input 是默认值，可以省略
  (with-open-file (in *filename*)
    (loop for line = (read-line in nil) ; 读取一行，读到末尾返回 nil
          while line                   ; 只要 line 不为 nil 就继续
          do (format t "读取到: ~A~%" line)))
  (format t "[读取] 完毕。~%"))

;;; 3. 进阶：读取 Lisp 对象 (read)
;;; 这是一个 Lisp 特有的黑科技：你可以直接把 Lisp 列表存进去，再直接读出来
(defun test-lisp-object-io ()
  (let ((my-data '(:name "Think" :score 100 :items (apple banana))))
    ;; 存入
    (with-open-file (s "object.data" :direction :output :if-exists :supersede :if-does-not-exist :create)
      (print my-data s)) ; 注意：print 会保留 Lisp 的结构信息
    
    ;; 读出
    (with-open-file (s "object.data")
      (let ((loaded-data (read s))) ; 直接用 read 还原成列表
        (format t "~%[对象读取] 还原后的数据: ~A~%" loaded-data)
        (format t "[对象读取] 检查名字: ~A~%" (getf loaded-data :name))))))

;; --- 执行测试 ---
(test-write)
(test-read)
(test-lisp-object-io)