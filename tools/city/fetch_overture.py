"""Скачивает кусок города из Overture Maps (открытый S3, без ключей) в отдельную папку.

Запуск:  python fetch_overture.py <папка_для_parquet>
Нужно:   pip install pyarrow
"""
import json
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import pyarrow as pa
import pyarrow.compute as pc
import pyarrow.fs as pafs
import pyarrow.parquet as pq

# Старые выпуски Overture удаляет: при ошибке «нет файлов» подставить свежий.
RELEASE = "2026-12-16.0"
LAYERS = [("buildings", "building"), ("transportation", "segment"), ("base", "water"), ("base", "land_use")]
HERE = Path(__file__).parent


def row_groups(s3, path, bbox):
    """Номера групп строк, которые задевают bbox: читаем только их, а не весь мир."""
    meta = pq.ParquetFile(s3.open_input_file(path)).metadata
    found = []
    for rg in range(meta.num_row_groups):
        st = {}
        for i in range(meta.num_columns):
            col = meta.row_group(rg).column(i)
            if col.path_in_schema.startswith("bbox."):
                st[col.path_in_schema[5:]] = col.statistics
        if (st["xmin"].min <= bbox[2] and st["xmax"].max >= bbox[0]
                and st["ymin"].min <= bbox[3] and st["ymax"].max >= bbox[1]):
            found.append((path, rg))
    return found


def read_group(s3, job, bbox):
    table = pq.ParquetFile(s3.open_input_file(job[0]), pre_buffer=True).read_row_group(job[1])
    box = table["bbox"].combine_chunks()
    inside = pc.and_(
        pc.and_(pc.less(box.field("xmin"), bbox[2]), pc.greater(box.field("xmax"), bbox[0])),
        pc.and_(pc.less(box.field("ymin"), bbox[3]), pc.greater(box.field("ymax"), bbox[1])))
    return table.filter(inside)


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    bbox = json.loads((HERE / "districts.json").read_text(encoding="utf-8"))["wide_bbox"]
    s3 = pafs.S3FileSystem(anonymous=True, region="us-west-2")
    for theme, kind in LAYERS:
        root = f"overturemaps-us-west-2/release/{RELEASE}/theme={theme}/type={kind}/"
        files = [f.path for f in s3.get_file_info(pafs.FileSelector(root)) if f.size]
        with ThreadPoolExecutor(32) as pool:
            jobs = [j for part in pool.map(lambda p: row_groups(s3, p, bbox), files) for j in part]
        with ThreadPoolExecutor(6) as pool:
            table = pa.concat_tables(pool.map(lambda j: read_group(s3, j, bbox), jobs))
        pq.write_table(table, out / f"{kind}.parquet")
        print(kind, table.num_rows)


if __name__ == "__main__":
    main()
