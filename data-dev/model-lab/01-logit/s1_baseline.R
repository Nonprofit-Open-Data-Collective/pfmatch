source("C:/Users/jdlec/Dropbox/00 - URBAN/00-GITHUB/pfmatch/data-dev/model-lab/01-logit/lib.R")
D <- load_data(); cand <- D$cand
cand[, p := NA_real_]
cal <- list()
for (k in 1:5) {
  m <- glm(label ~ rule_score, family = binomial, data = cand[fold != k])
  cand[fold == k, p := predict(m, newdata = cand[fold == k], type = "response")]
  cal[[k]] <- data.table(fold = k, b0 = coef(m)[1], b1 = coef(m)[2])
}
print(rbindlist(cal))
# calibration of rule score: bins
cand[, bin := cut(rule_score, c(0, .5, .6, .7, .8, .9, 1))]
print(cand[, .(n = .N, pos = sum(label), rate = round(mean(label), 4), mean_p = round(mean(p), 4)), keyby = bin])
# among group top picks
top <- cand[order(grant_id, -rule_score)][, .SD[1], by = grant_id]
top[, bin := cut(rule_score, c(0, .6, .7, .8, .9, .95, 1))]
print(top[, .(n = .N, right = sum(label), rate = round(mean(label), 3)), keyby = bin])
oof <- cand[, .(grant_id, ein = ein_d, p)]
saveRDS(oof, file.path(OUT, "oof_baseline.rds"))
print(quick_eval(oof, "logit_rule_score"))
