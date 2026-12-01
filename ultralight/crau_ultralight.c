// SPDX-License-Identifier: GPL-2.0-only
/* UltraLight R14: independent maximum-only QoS votes; no MMIO, no voltage
 * programming, no changes to Samsung CFLM, WALT, input booster or DDR/LLCC.
 * Load neutral, then explicitly enable through the module parameter.
 */
#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/cpufreq.h>
#include <linux/pm_qos.h>
#include <linux/mutex.h>
#include <linux/cpumask.h>
#include <linux/moduleparam.h>
#include <linux/errno.h>

struct ul_vote {
    unsigned int cpu;
    unsigned int hwmax;
    unsigned int cap;
    struct cpufreq_policy *policy;
    struct freq_qos_request req;
};

static struct ul_vote votes[] = {
    { .cpu = 4, .hwmax = 2496000, .cap = 2112000 },
    { .cpu = 7, .hwmax = 2995200, .cap = 2400000 },
};
static DEFINE_MUTEX(ul_lock);
static bool ready, enabled, faulted, pinned;
module_param_named(faulted, faulted, bool, 0444);

static bool valid_policy(struct ul_vote *v)
{
    struct cpufreq_policy *p = v->policy;
    struct cpufreq_frequency_table *pos;
    if (!p || p->cpuinfo.max_freq != v->hwmax || !p->freq_table)
        return false;
    if (v->cpu == 4) {
        if (cpumask_weight(p->related_cpus) != 3 ||
            !cpumask_test_cpu(4, p->related_cpus) ||
            !cpumask_test_cpu(5, p->related_cpus) ||
            !cpumask_test_cpu(6, p->related_cpus))
            return false;
    } else if (cpumask_weight(p->related_cpus) != 1 ||
               !cpumask_test_cpu(7, p->related_cpus)) {
        return false;
    }
    /* Advisory check of the current effective CPUFreq floor. The QoS
     * core still arbitrates concurrent requests; never change any floor.
     * freq_qos_read_value is not in the verified GKI export list. */
    if (READ_ONCE(p->min) > v->cap)
        return false;
    cpufreq_for_each_valid_entry(pos, p->freq_table)
        if (pos->frequency == v->cap)
            return true;
    return false;
}

/* Remove only our own requests; do not restore an aggregate effective limit.
 * If removal fails, keep the module pinned and retain the policy reference.
 */
static int ul_remove(void)
{
    int i, rc = 0;
    for (i = ARRAY_SIZE(votes) - 1; i >= 0; i--) {
        struct ul_vote *v = &votes[i];
        if (freq_qos_request_active(&v->req)) {
            int ret = freq_qos_remove_request(&v->req);
            if (ret < 0) {
                rc = ret;
                pr_err("ultralight: removal failed cpu%u: %d\n", v->cpu, ret);
                continue;
            }
        }
        if (v->policy) {
            cpufreq_cpu_put(v->policy);
            v->policy = NULL;
        }
    }
    faulted = rc < 0;
    enabled = faulted;
    if (!faulted && pinned) {
        pinned = false;
        module_put(THIS_MODULE);
    }
    return rc;
}

static int ul_add(void)
{
    int i, ret = -EINVAL;
    if (!try_module_get(THIS_MODULE))
        return -ENODEV;
    pinned = true;
    for (i = 0; i < ARRAY_SIZE(votes); i++) {
        votes[i].policy = cpufreq_cpu_get(votes[i].cpu);
        if (!valid_policy(&votes[i]))
            goto fail;
    }
    if (votes[0].policy == votes[1].policy)
        goto fail;
    for (i = 0; i < ARRAY_SIZE(votes); i++) {
        struct ul_vote *v = &votes[i];
        ret = freq_qos_add_request(&v->policy->constraints, &v->req,
                                   FREQ_QOS_MAX, v->cap);
        if (ret < 0)
            goto fail;
    }
    enabled = true;
    pr_info("ultralight: independent MAX votes Gold=2112000 Prime=2400000\n");
    return 0;
fail:
    if (ul_remove() < 0)
        return -EIO;
    return ret;
}

static int ul_set(const char *s, const struct kernel_param *kp)
{
    bool want;
    int ret = kstrtobool(s, &want);
    if (ret)
        return ret;
    mutex_lock(&ul_lock);
    if (!ready) {
        ret = -EPERM; /* cannot activate via insmod arguments */
    } else if (!want) {
        ret = ul_remove();
    } else if (faulted) {
        ret = -EIO;
    } else if (enabled) {
        ret = 0;
    } else {
        ret = ul_add();
    }
    mutex_unlock(&ul_lock);
    return ret;
}
/* Report our own state without an additional uncorroborated import. */
static int ul_get(char *buf, const struct kernel_param *kp)
{
    buf[0] = READ_ONCE(enabled) ? 'Y' : 'N';
    buf[1] = '\n';
    buf[2] = '\0';
    return 2;
}
static const struct kernel_param_ops ul_ops = {
    .set = ul_set,
    .get = ul_get,
};
module_param_cb(enable, &ul_ops, &enabled, 0600);

static int __init ul_init(void)
{
    ready = true;
    pr_info("ultralight: loaded neutral; no QoS votes yet\n");
    return 0;
}
static void __exit ul_exit(void)
{
    ready = false;
    /* Active votes pin this module; normal unload is possible only neutral. */
    WARN_ON(enabled || faulted || pinned);
}
module_init(ul_init);
module_exit(ul_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("UltraLight GZH4 R14 independent maximum frequency QoS");
