# 阿里云香港约 4 元/月：从开机到连上 HY2

使用阿里云中国站。电脑准备好 Git 和 SSH，打开 macOS、Linux 或 Windows 的 WSL 终端。**先导入镜像，再买实例**，已买的 20 GiB 系统盘不能直接缩到 1 GiB。

这次计算费和盘费合计 `(0.004608 + 0.0009196) × 730 ≈ 4.04 元/月`。抢占价会变，实例可能被收回；流量超额、快照和 OSS 另计。适合个人实验，不放唯一一份数据。

## 1. 先确认免费流量

1. 登录[阿里云中国站](https://www.aliyun.com/)，完成实名。下单提示可用额度不足再充值。这次要求 100 元，是账户余额，不是月费。
2. 打开 [CDT 控制台](https://cdt.console.aliyun.com/overview)，找到「云产品升级至 CDT 计费」，确认 **云服务器 ECS** 显示「已升级」或「默认已升级」。已有其他业务的账号，先看升级影响。
3. 查看「非中国内地」本月剩余额度。香港用的是**账号共享的 200 GB/月**，不是每台 200 GB。没有看到抵扣资格就先别跑流量。

## 2. 做一把登录密钥

在**自己电脑**上运行。已有同名文件不要覆盖。

```sh
mkdir -p ~/.ssh
ssh-keygen -t rsa -b 4096 -f ~/.ssh/hk-alpine -C hk-alpine
cat ~/.ssh/hk-alpine.pub
```

复制 `ssh-rsa` 开头的整行。进入 [ECS 控制台](https://ecs.console.aliyun.com/) → 地域选「中国香港」→ 密钥对 → 创建密钥对 → 导入已有公钥，取名 `hk-alpine`。**不带 `.pub` 的文件是私钥，不要上传。**

## 3. 导入 1 GiB 镜像

1. 下载 [Alpine 3.25.0 x86_64 cloud-init 的 QCOW2](https://dl-cdn.alpinelinux.org/alpine/v3.25/releases/cloud/alpine-3.25.0-x86_64-cloudinit-r0.qcow2)（[官方校验值](https://dl-cdn.alpinelinux.org/alpine/v3.25/releases/cloud/alpine-3.25.0-x86_64-cloudinit-r0.qcow2.sha512)）。不要下 ISO。
2. [OSS 控制台](https://oss.console.aliyun.com/) → 创建 Bucket → 中国香港、标准存储、私有、阻止公共访问。上传刚才的文件。
3. 等上传完成，复制对象地址，格式是 `https://你的桶名.oss-cn-hongkong.aliyuncs.com/文件名.qcow2`。不要带 `?` 后的临时签名，也不用开放公共读。
4. ECS → 中国香港 → 镜像 → 导入镜像。按提示开通快照、授权 ECS 读取 OSS，粘贴对象地址。名称填 `alpine-hk`，选 **Linux / Others Linux、x86_64、BIOS、QCOW2、系统盘 1 GiB**。
5. 等自定义镜像显示「可用」，确认容量为 **1 GiB** 再继续。

## 4. 创建香港实例

ECS → 实例 → 创建实例 → 自定义购买，照表选：

| 页面选项 | 填什么 |
| --- | --- |
| 地域 / 付费类型 | 中国香港（这次是 D 区）/ 抢占式实例 |
| 使用时长 / 出价 / 中断模式 | 无确定使用时长 / 自动出价 / 节省停机 |
| 规格 | `ecs.e-c4m1.large`，2 核、512 MiB |
| 镜像 / 系统盘 | 自定义镜像 `alpine-hk` / ESSD PL0 **1 GiB**，随实例释放 |
| 网络 | 同可用区的 VPC 和交换机，分配公网 IPv4，BGP 多线，**按使用流量**，峰值 100 Mbps |
| 安全组入方向 | TCP `22` 只放行管理电脑公网 IP `/32`；UDP `29999` 放行客户端公网 IP `/32`，换网后更新来源 |
| 登录凭证 | 密钥对 `hk-alpine` |

**先别下单。** 展开「高级选项 → 实例自定义数据」，选明文，粘贴下面整段。把单引号里的中文替换为第 2 步的整行公钥，保留单引号和缩进。这样首次启动就能写入密钥。

```yaml
#cloud-config
runcmd:
  - |
    set -eu
    d=/home/alpine/.ssh
    mkdir -p "$d"
    printf '%s\n' '替换为你的整行公钥' >> "$d/authorized_keys"
    chown -R alpine:alpine "$d"
    chmod 700 "$d"
    chmod 600 "$d/authorized_keys"
```

最后再查 **1 台、1 GiB、按流量、不是精品线**，核对右侧小时价，取消不需要的付费附加项再下单。显示 20 GiB 就退回检查镜像。等「运行中」，复制**公网 IPv4**。

## 5. 登录，装好 HY2

在**电脑同一个终端**运行，第一行换成你的真实公网 IP。首次连接先核对 SSH 主机指纹。

```sh
HK=203.0.113.10
ssh -i ~/.ssh/hk-alpine alpine@"$HK" 'doas -n id -u'
```

看到 `0` 再继续。下列命令只用于上面的**全新实例**，先查看[安装脚本](../alpine/setup.sh)。不要运行仓库根目录的 `hysteria.sh`。

```sh
git clone --depth 1 https://github.com/xyf0104/hysteria2.git hk-guide
scp -i ~/.ssh/hk-alpine -r hk-guide/alpine alpine@"$HK":hy2-kit
ssh -i ~/.ssh/hk-alpine alpine@"$HK" "doas -n sh hy2-kit/setup.sh $HK"
```

看到 `Local QUIC OK` 和 `hysteria2://` 开头的链接，说明本机服务已启动。脚本生成随机密码和自签证书，设置 UDP `29999`、BBR、256 MiB zram、开机自启、限流和健康检查。

## 6. 在手机或电脑上连接

复制整条链接 → 在支持 Hysteria 2 和 `pinSHA256` 的客户端里选「从剪贴板导入」→ 选中节点 → 连接。要扫码就运行下面这行；要重新查看链接，把 `qr` 改为 `link`。**两者都含密码，别发给别人。**

```sh
ssh -i ~/.ssh/hk-alpine alpine@"$HK" 'doas -n /usr/local/sbin/hy2-profile qr'
```

确认客户端保留了证书指纹，不要只勾「跳过验证」。让浏览器流量走该节点，打开[出口检测](https://www.cloudflare.com/cdn-cgi/trace)，`ip=` 等于实例公网 IP 才算连通。本次换 IP 后实测 `loc=HK`，本地 Ping 约 36 ms，不同线路结果会变。

## 7. 查流量、换 IP、排错

**查用量**：CDT 看全账号，下面这条看本机。`enforced: true` 表示限流已加载，`blocked: true` 表示已达上限。

```sh
ssh -i ~/.ssh/hk-alpine alpine@"$HK" 'doas -n /usr/local/sbin/hy2-quota status'
```

脚本按北京时间每月 1 日零点附近重置。公开版按 **195 GB**（1950 亿字节）限制，较实机的 195 GiB 保守。统计 `eth0` 出站，到限只拦 HY2，保留 SSH。**这不是账单硬上限**，账号有其他用量时，安装前先调低 [LIMIT](../alpine/hy2-quota#L16)。

**换 IP**：先备好控制台登录方式。原 IP 会丢失，连接会断，新 IP 不一定更好。

- 创建后 6 小时内：普通停机 → 全部操作 → 网络和安全组 → 更换公网 IP → 启动。次数和资格以页面为准。
- 超过 6 小时：本次在「基本信息 → 更改带宽」保持按使用流量，改 `0 Mbps`，等旧 IP 消失，再恢复 `100 Mbps`。**仅当页面明确提示会释放、重新分配固定公网 IP 时使用**，不适用于 EIP。
- 把下面的示例 IP 换成新公网 IP，在电脑终端运行，再导入新链接。首次连接新地址要核对原主机指纹。

```sh
HK=203.0.113.20
ssh -i ~/.ssh/hk-alpine alpine@"$HK" "doas -n /usr/local/sbin/hy2-profile move $HK"
```

| 遇到的问题 | 先这样查 |
| --- | --- |
| SSH 超时 / `Permission denied` | 等首次启动完成，核对 TCP 22 来源、用户名 `alpine`、私钥与第 4 步公钥。事后补用户数据，普通重启不会重跑首次初始化；有数据别直接重装。 |
| SSH 能连，HY2 超时 | 核对 UDP 29999、当前客户端公网 IP、证书指纹和 `blocked`。换 IP 刚完成时等一会儿再试。 |
| 不用了还扣费 | 普通停机仍计费。备份后再释放不用的实例，逐项检查云盘、快照、自定义镜像和 OSS 文件。 |

参考：[叨叨（鹭探长）的原帖](https://x.com/yang132903/status/2132792760331554984) · [CDT 定价](https://help.aliyun.com/zh/cdt/internet-data-transfers/) · [更改带宽](https://help.aliyun.com/zh/ecs/user-guide/modify-the-bandwidth-configurations) · [HY2 客户端](https://www.hy2.io/zh/docs/advanced/Full-Client-Config/)
