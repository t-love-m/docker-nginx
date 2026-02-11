#!/bin/bash

# 构建和提取编译好的nginx脚本（x86_64架构，适配RHEL 7.8）

set -e

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}开始构建nginx Docker镜像（x86_64架构）...${NC}"
echo -e "${YELLOW}目标系统：RHEL 7.8 (Maipo)${NC}"

# 构建Docker镜像（指定x86_64/amd64平台）
docker build --platform linux/amd64 -t nginx-builder .

if [ $? -eq 0 ]; then
    echo -e "${GREEN}Docker镜像构建成功！${NC}"
else
    echo -e "${RED}Docker镜像构建失败！${NC}"
    exit 1
fi

echo -e "${YELLOW}创建本地nginx输出目录...${NC}"

# 创建本地输出目录
mkdir -p nginx-output

# 从builder阶段提取编译好的nginx到本地
echo -e "${GREEN}提取编译好的nginx到本地目录...${NC}"

# 使用临时容器从builder镜像复制文件
docker build --platform linux/amd64 --target builder -t nginx-builder-temp -f Dockerfile . > /dev/null 2>&1

# 运行临时容器并复制文件
docker run --rm --platform linux/amd64 -v "$(pwd)/nginx-output:/extract" nginx-builder-temp cp -r /output/nginx /extract/

echo -e "${GREEN}nginx已成功提取到 ./nginx-output/nginx/ 目录${NC}"

# 显示输出目录内容
echo -e "${YELLOW}输出目录内容：${NC}"
ls -la nginx-output/nginx/

# 检查文件架构
echo -e "${YELLOW}文件架构信息：${NC}"
if command -v file &> /dev/null; then
    file nginx-output/nginx/nginx
else
    echo "file命令不可用，跳过架构检查"
fi

echo -e "${GREEN}✅ 构建完成！${NC}"
echo -e "${YELLOW}========================================${NC}"
echo -e "${GREEN}使用方式：${NC}"
echo -e "1. 将 nginx-output/nginx/ 目录复制到目标服务器任意位置"
echo -e "2. 进入nginx目录，运行: ${GREEN}./start.sh${NC}"
echo -e ""
echo -e "${YELLOW}或者手动启动：${NC}"
echo -e "./nginx -c ./conf/nginx.conf"
echo -e ""
echo -e "${YELLOW}目录结构：${NC}"
echo -e "  nginx              - 可执行文件"
echo -e "  conf/              - 配置文件"
echo -e "  html/              - 静态文件"
echo -e "  logs/              - 日志目录"
echo -e "  start.sh           - 启动脚本"
echo -e ""
echo -e "${YELLOW}注意：此版本适用于 RHEL 7.8 / CentOS 7 (x86_64)${NC}"
echo -e "${YELLOW}依赖库：glibc 2.17+, openssl, pcre, zlib${NC}"
echo -e "${YELLOW}========================================${NC}"