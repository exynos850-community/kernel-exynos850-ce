<h1>
    <picture>
        <source media="(prefers-color-scheme: dark)" srcset="https://github.com/user-attachments/assets/4c12fa6f-fa5e-42da-b66e-c616a9f5d01d">
        <source media="(prefers-color-scheme: light)" srcset="https://github.com/user-attachments/assets/e6dccdd1-b2c3-4b7f-bd75-dbbd6c7947bf">
        <img alt="" width="22" height="22" src="https://github.com/user-attachments/assets/e6dccdd1-b2c3-4b7f-bd75-dbbd6c7947bf">
    </picture>
    Exynos 850 Kernel Source Tree <sup><kbd><b>s5e3830</b></kbd></sup>
</h1>

This repository contains the [Linux 4.19 kernel source tree](https://opensource.samsung.com/uploadList) for the <b>Samsung Exynos 850</b> platform <i>(targeting devices such as Galaxy M12/A12/A21s/A13/M13 variants)</i>, paired with the UKBuild legacy kernel builder and source-tree cleanup utility.

> [!WARNING]
> This repository is experimental and currently WIP! It only builds for M127XX and A127XX devices.

### Build
Build the kernel using the command below, it will automatically install any needed dependencies, build the kernel and package it as an AnyKernel flashable zip (only when the repository root contains 'anykernel' directory) inside a custom artifacts folder:
```sh
./ukbuild.sh <target>
```

To list targets, use the command below:
```
./ukbuild.sh list
```

To clean all build artifacts, use the command below:
```
./ukbuild.sh clean
```

### Patches
To apply a patch, use the command below:
```sh
git apply patches/PATCH_NAME_HERE.patch
```

If you want to apply the patch for a specific build, you can also add it to `UKBUILD_PATCHES` environment variable like so:
```sh
export UKBUILD_PATCHES="<patches, seperated by semicolon>"
./ukbuild.sh <target>
```

Here's an example that you can try:
```sh
export UKBUILD_PATCHES="boresched-4.19.111;mapleiosched-4.19.111"
./ukbuild.sh m12nsxx
```

If you want to submit your patches to this repository, make sure to add them inside `patches/` directory and commit them to your own fork, create a [Pull Request](https://docs.github.com/en/pull-requests/reference/pull-requests) so we can inspect them and add them if they are suitable.
