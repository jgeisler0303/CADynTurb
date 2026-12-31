function correct = verifyOpenFAST(openfast_path)
[res, msg]= system([openfast_path ' -h']);
msg_lines = splitlines(msg);
correct = res==0 && numel(msg_lines) >= 12 && contains(msg_lines{12}, 'OpenFAST-v5.0.1');
