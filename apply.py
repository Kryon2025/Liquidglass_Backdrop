#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""安装 / 恢复「液态玻璃官网风设置页」补丁。

用法:
    python apply.py "<Class Widgets 2 程序目录>"            # 应用补丁（首次会备份原 Settings.qml）
    python apply.py "<Class Widgets 2 程序目录>" --restore   # 恢复原始设置窗口

程序目录指包含 Class Widgets 2.exe 的目录；脚本会修改
src/qml/ClassWidgets/Windows/Settings.qml。
"""
import argparse, shutil, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
PATCH = HERE / '宿主补丁' / 'Settings.qml'
REL = Path('src/qml/ClassWidgets/Windows/Settings.qml')

def main():
    ap = argparse.ArgumentParser(description='安装/恢复液态玻璃官网风设置页')
    ap.add_argument('app_dir', help='Class Widgets 2 程序目录（含 exe）')
    ap.add_argument('--restore', action='store_true', help='恢复原始 Settings.qml')
    a = ap.parse_args()
    target = Path(a.app_dir) / REL
    backup = target.with_name(target.name + '.liquidglass-backup')
    if a.restore:
        if not backup.exists():
            print('[失败] 找不到备份文件:', backup)
            print('      如备份已被删除，请从同版本主程序重新取回该文件。')
            return 1
        shutil.copyfile(backup, target)
        backup.unlink()
        print('[完成] 已恢复原始设置窗口，请重启 Class Widgets 2。')
        return 0
    if not target.exists():
        print('[失败] 找不到目标文件:', target)
        print('      请确认参数是 Class Widgets 2 的程序目录（里面有 src/qml 与 exe）。')
        return 1
    if not backup.exists():
        shutil.copyfile(target, backup)
        print('[备份] 原文件 ->', backup.name)
    else:
        print('[提示] 已有备份，保留首次备份不覆盖。')
    shutil.copyfile(PATCH, target)
    print('[完成] 已写入官网风设置窗口，请重启 Class Widgets 2。')
    print('      想还原时执行: python apply.py "%s" --restore' % a.app_dir)
    return 0

if __name__ == '__main__':
    sys.exit(main())
