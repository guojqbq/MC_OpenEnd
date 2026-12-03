function results = audit_release_results()
%AUDIT_RELEASE_RESULTS Collect fresh simulation records with publication deltas.
root=fileparts(fileparts(mfilename('fullpath')));
archive=fullfile(root,'.refs','star_thd_v03','RM108_StarTHD_v0_3');
if ~isfolder(archive)
    publishedCopy=fullfile(root,'results','raw','published-v03');
    unzip(fullfile(root,'.refs','RM108_StarTHD_v0_3.zip'),publishedCopy);
    archive=fullfile(publishedCopy,'RM108_StarTHD_v0_3');
end
relative=fullfile('results','validation','v0.3_rm108_star_7kHz_thd_optimization','optimized');
published=readtable(fullfile(archive,relative,'matrix_summary_v0_3.csv'),'TextType','string');
base=table(published.Case,published.CommandSpeed_rpm,published.CommandTorque_Nm, ...
    published.THD5kMax_pct,published.Nonfundamental50kMax_pct, ...
    'VariableNames',{'Case','Speed_rpm','Torque_Nm','PublishedTHD5k_pct','PublishedNF50k_pct'});
base.NativeTHD5k_pct=nan(height(base),1);
base.NativeNF50k_pct=nan(height(base),1);
base.FixedTHD5k_pct=nan(height(base),1);
base.FixedNF50k_pct=nan(height(base),1);
base.NativeRun=strings(height(base),1);
base.FixedRun=strings(height(base),1);
raw=fullfile(root,'results','raw');
for speed=2000:1000:4000
    folder=fullfile(raw,sprintf('release-%d',speed));
    files=[dir(fullfile(folder,'run.log')); dir(fullfile(folder,'resume.log'))];
    for k=1:numel(files), readLog(fullfile(files(k).folder,files(k).name),'Native'); end
end
logs=dir(fullfile(raw,'fixed-star-*.log'));
for k=1:numel(logs), readLog(fullfile(logs(k).folder,logs(k).name),'Fixed'); end
base.NativeTHD5k_delta_pp=base.NativeTHD5k_pct-base.PublishedTHD5k_pct;
base.FixedTHD5k_delta_pp=base.FixedTHD5k_pct-base.NativeTHD5k_pct;
base.NativeNF50k_delta_pp=base.NativeNF50k_pct-base.PublishedNF50k_pct;
base.FixedNF50k_delta_pp=base.FixedNF50k_pct-base.NativeNF50k_pct;
results=base;
writetable(results,fullfile(root,'results','release_v03_comparison.csv'));

    function readLog(file,group)
        entries=regexp(fileread(file),'MATRIX_CASE_DONE=(\[?\{[^\r\n]+\}\]?)','tokens');
        for j=1:numel(entries)
            data=jsondecode(entries{j}{1});
            row=base.Case==string(data.Case);
            base.([group 'THD5k_pct'])(row)=data.THD5kMax_pct;
            base.([group 'NF50k_pct'])(row)=data.Nonfundamental50kMax_pct;
            base.([group 'Run'])(row)=string(erase(file,[root filesep]));
        end
    end
end
