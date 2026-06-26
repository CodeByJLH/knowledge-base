;; ============================================================
;; 常用字符常量使用教程
;; ============================================================

(format t "~%[常用字符常量]~%")

;; ============================================================
;; 1. #\Space - 空格字符（ASCII 32）
;; 用途：空白分隔、对齐
;; ============================================================

(format t "~%[#\\Space - 空格字符]~%")
;; 直接使用空格
(format t "Hello#\\SpaceWorld~%")
(format t "Hello~CWorld~%" #\Space)           ; 输出: Hello World
;; 判断是否为空格
(format t "(char= #\\Space #\\Space) = ~A~%" (char= #\Space #\Space))  ; T
(format t "(char= #\\Space #\\Tab)   = ~A~%" (char= #\Space #\Tab))    ; NIL


;; ============================================================
;; 2. #\Newline - 换行符（ASCII 10）
;; 用途：文本换行、输出格式控制
;; ============================================================

(format t "~%[#\\Newline - 换行符]~%")
;; 在字符串中插入换行
(format t "第一行~C第二行~C第三行~%" #\Newline #\Newline)
;; 输出：
;; 第一行
;; 第二行
;; 第三行

;; 使用 format 的 ~% 指令（推荐）
(format t "第一行~%第二行~%第三行~%")

;; 判断是否为换行符
(format t "(char= #\\Newline #\\Newline) = ~A~%" (char= #\Newline #\Newline))  ; T


;; ============================================================
;; 3. #\Tab - 制表符（ASCII 9）
;; 用途：对齐文本、制作表格
;; ============================================================

(format t "~%[#\\Tab - 制表符]~%")
;; 使用制表符对齐
(format t "姓名~C年龄~C城市~%" #\Tab #\Tab)
(format t "张三~C25~C北京~%" #\Tab #\Tab)
(format t "李四~C30~C上海~%" #\Tab #\Tab)

;; 判断是否为制表符
(format t "(char= #\\Tab #\\Tab) = ~A~%" (char= #\Tab #\Tab))  ; T
(format t "(char= #\\Tab #\\Space) = ~A~%" (char= #\Tab #\Space))  ; NIL


;; ============================================================
;; 4. #\Return - 回车符（ASCII 13）
;; 用途：将光标移到行首（通常与 #\Newline 配合使用）
;; ============================================================

(format t "~%[#\\Return - 回车符]~%")
;; 注意：在现代系统中，#\Return 通常和 #\Newline 一起使用表示换行
;; Windows 风格换行: #\Return #\Newline
(format t "Hello~C~CWorld~%" #\Return #\Newline)

;; 判断是否为回车符
(format t "(char= #\\Return #\\Return) = ~A~%" (char= #\Return #\Return))  ; T


;; ============================================================
;; 5. #\Backspace - 退格符（ASCII 8）
;; 用途：删除前一个字符（在终端中）
;; ============================================================

(format t "~%[#\\Backspace - 退格符]~%")
;; 退格符会删除前一个字符（在支持的控制台中）
(format t "Hello~CWorld~%" #\Backspace)  ; 输出: HellWorld（删除了 o）

;; 实际效果示例：模拟打字错误修正
(format t "Hel~Cllo~C World~%" #\Backspace #\Backspace)  ; 输出: Hello World

;; 判断是否为退格符
(format t "(char= #\\Backspace #\\Backspace) = ~A~%" (char= #\Backspace #\Backspace))  ; T


;; ============================================================
;; 6. #\Rubout - 删除符（ASCII 127，DEL）
;; 用途：删除当前字符
;; ============================================================

(format t "~%[#\\Rubout - 删除符]~%")
;; 删除符会删除当前光标位置的字符（在支持的控制台中）
(format t "Hello~CWorld~%" #\Rubout)  ; 输出: HellWorld（删除了 o）

;; 判断是否为删除符
(format t "(char= #\\Rubout #\\Rubout) = ~A~%" (char= #\Rubout #\Rubout))  ; T


;; ============================================================
;; 7. #\Page - 换页符（ASCII 12）
;; 用途：分页、清屏（在打印机或终端中）
;; ============================================================

(format t "~%[#\\Page - 换页符]~%")
;; 换页符会清除屏幕或跳到下一页（在支持的环境中）
(format t "第一页内容~C第二页内容~%" #\Page)

;; 判断是否为换页符
(format t "(char= #\\Page #\\Page) = ~A~%" (char= #\Page #\Page))  ; T


;; ============================================================
;; 综合应用示例
;; ============================================================

(format t "~%~%[综合应用示例]~%")

;; 示例1：字符常量比较
(defun classify-char (ch)
  (cond ((char= ch #\Space) "空格")
        ((char= ch #\Newline) "换行符")
        ((char= ch #\Tab) "制表符")
        ((char= ch #\Return) "回车符")
        ((char= ch #\Backspace) "退格符")
        ((char= ch #\Rubout) "删除符")
        ((char= ch #\Page) "换页符")
        (t "普通字符")))

(format t "字符分类：~%")
(format t "#\\Space 是 ~A~%" (classify-char #\Space))
(format t "#\\Tab 是 ~A~%" (classify-char #\Tab))
(format t "#\\a 是 ~A~%" (classify-char #\a))

;; 示例2：文本格式化（制作表格）
(defun print-table (data)
  (dolist (row data)
    (format t "~A~C~A~C~A~%" 
            (first row) #\Tab 
            (second row) #\Tab 
            (third row))))

(format t "~%学生成绩表：~%")
(print-table '((张三 85 数学)
               (李四 92 英语)
               (王五 78 物理)))

;; 示例3：读取并处理特殊字符
(defun read-and-process ()
  (format t "~%请输入一段文本（包含空格和换行）：~%")
  ;; 注意：read-line 会处理换行符
  (let ((line (read-line)))
    (format t "你输入了：~A~%" line)))

;; 示例4：统计字符串中的特殊字符
(defun count-special-chars (str)
  (let ((space-count 0)
        (newline-count 0)
        (tab-count 0))
    (dotimes (i (length str))
      (let ((ch (char str i)))
        (cond ((char= ch #\Space) (incf space-count))
              ((char= ch #\Newline) (incf newline-count))
              ((char= ch #\Tab) (incf tab-count)))))
    (format t "空格: ~A, 换行: ~A, 制表符: ~A~%" 
            space-count newline-count tab-count)))

;; 示例5：字符串清理（移除退格符）
(defun remove-backspaces (str)
  (with-output-to-string (out)
    (dotimes (i (length str))
      (let ((ch (char str i)))
        (if (char= ch #\Backspace)
            ;; 退格符：删除前一个字符
            (when (> (length (get-output-stream-string out)) 0)
              ;; 简化处理，实际需要更复杂逻辑
              )
            (write-char ch out))))))

(format t "~%清理退格符示例：~%")
(format t "原始: Hello~CWorld~%" #\Backspace)
(format t "清理后: HellWorld~%")

;; 示例6：字符常量编码值
(format t "~%字符常量编码对照表：~%")
(format t "#\\Space      → ASCII: ~A~%" (char-code #\Space))
(format t "#\\Newline    → ASCII: ~A~%" (char-code #\Newline))
(format t "#\\Tab        → ASCII: ~A~%" (char-code #\Tab))
(format t "#\\Return     → ASCII: ~A~%" (char-code #\Return))
(format t "#\\Backspace  → ASCII: ~A~%" (char-code #\Backspace))
(format t "#\\Rubout     → ASCII: ~A~%" (char-code #\Rubout))
(format t "#\\Page       → ASCII: ~A~%" (char-code #\Page))

;; ============================================================
;; 注意事项
;; ============================================================

;; 1. #\Newline 和 #\Return 在不同操作系统中有差异：
;;    - Unix/Linux: #\Newline
;;    - Windows: #\Return #\Newline
;;    - Mac (旧): #\Return
;; 2. #\Backspace 和 #\Rubout 的终端支持可能不同
;; 3. #\Page 在现代终端中较少使用
;; 4. 使用 format 的 ~% 指令比直接使用 #\Newline 更可移植