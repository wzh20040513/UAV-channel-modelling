import sqlite3

conn = sqlite3.connect('users.db')
cursor = conn.cursor()

# 查询所有用户
cursor.execute("SELECT * FROM users")
rows = cursor.fetchall()

print("ID | 用户名 | 密码")
print("-" * 20)
for row in rows:
    print(f"{row[0]} | {row[1]} | {row[2]}")

conn.close()