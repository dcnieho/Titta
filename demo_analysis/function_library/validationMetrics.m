function metrics = validationMetrics(session)
% Return left/right pairs for accuracy, RMS, STD (degrees) and data loss
% (%). Missing eyes and sessions without usable validation stay NaN.
metrics = nan(1,8);
summary = Titta.getValidationSummary(session);
if ~isstruct(summary), summary = table2struct(summary); end
for row=reshape(summary,1,[])
    if row.Selected
        metrics(1+strcmp(row.Eye,'right'):2:end) = [row.Accuracy row.RMS row.STD 100*row.DataLoss];
    end
end
end
