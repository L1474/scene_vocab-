"""ECDict CSV → SQLite 转换脚本

将 ecdict.csv（77万词）转为 stardict.db（约 93MB）。

用法：
    cd D:\my-word
    py scripts\convert_dict.py

输入：scripts/data/ecdict.csv
输出：项目根目录 stardict.db
"""

import csv
import sqlite3
import os
import time

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
CSV_FILE = os.path.join(SCRIPT_DIR, "data", "ecdict.csv")
DB_FILE = os.path.join(PROJECT_ROOT, "stardict.db")

# ECDict CSV 列名 → SQLite 列名
COLUMNS = [
    "word", "sw", "phonetic", "definition", "translation",
    "pos", "collins", "oxford", "tag", "bnc", "frq",
    "exchange", "detail", "audio",
]

CREATE_TABLE_SQL = """
CREATE TABLE IF NOT EXISTS stardict (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    word TEXT NOT NULL,
    sw TEXT,
    phonetic TEXT,
    definition TEXT,
    translation TEXT,
    pos TEXT,
    collins INTEGER,
    oxford INTEGER,
    tag TEXT,
    bnc INTEGER,
    frq INTEGER,
    exchange TEXT,
    detail TEXT,
    audio TEXT
)
"""

CREATE_INDEXES_SQL = [
    "CREATE INDEX IF NOT EXISTS idx_stardict_word ON stardict(word)",
    "CREATE INDEX IF NOT EXISTS idx_stardict_sw ON stardict(sw)",
]


def main():
    if not os.path.exists(CSV_FILE):
        print(f"❌ 找不到 {CSV_FILE}，请把 ecdict.csv 放在当前目录下")
        return

    # 删除旧数据库
    if os.path.exists(DB_FILE):
        os.remove(DB_FILE)
        print(f"🗑️  已删除旧的 {DB_FILE}")

    conn = sqlite3.connect(DB_FILE)
    conn.execute("PRAGMA journal_mode=OFF")
    conn.execute("PRAGMA synchronous=OFF")
    conn.execute("PRAGMA cache_size=100000")

    conn.execute(CREATE_TABLE_SQL)

    # 读 CSV 并批量插入
    print(f"📖 读取 {CSV_FILE} ...")
    t0 = time.time()

    batch = []
    batch_size = 5000
    total = 0

    with open(CSV_FILE, "r", encoding="utf-8") as f:
        reader = csv.reader(f)
        header = next(reader, None)  # 跳过表头

        placeholders = ",".join(["?"] * len(COLUMNS))
        insert_sql = f"INSERT INTO stardict ({','.join(COLUMNS)}) VALUES ({placeholders})"

        for row in reader:
            # 补齐不足的列
            values = row[:len(COLUMNS)] + [None] * max(0, len(COLUMNS) - len(row))
            # 数值列：collins, oxford, bnc, frq
            for i in (6, 7, 9, 10):  # collins=6, oxford=7, bnc=9, frq=10
                try:
                    values[i] = int(values[i]) if values[i] and values[i].strip() else None
                except (ValueError, IndexError):
                    values[i] = None
            batch.append(tuple(values))

            if len(batch) >= batch_size:
                conn.executemany(insert_sql, batch)
                total += len(batch)
                elapsed = time.time() - t0
                print(f"  已导入 {total:,} 条 ({elapsed:.1f}s)")
                batch.clear()

    # 剩余
    if batch:
        conn.executemany(insert_sql, batch)
        total += len(batch)

    conn.commit()
    print(f"✅ 数据导入完成：{total:,} 条，耗时 {time.time() - t0:.1f}s")

    # 建索引
    print("🔍 创建索引 ...")
    for sql in CREATE_INDEXES_SQL:
        conn.execute(sql)
    conn.commit()

    conn.close()

    # 文件大小
    size_mb = os.path.getsize(DB_FILE) / (1024 * 1024)
    print(f"📦 {DB_FILE} 大小：{size_mb:.1f} MB")
    print("✅ 完成！stardict.db 已生成到项目根目录")


if __name__ == "__main__":
    main()
