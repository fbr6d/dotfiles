function gcn --description 'git commit, 메시지는 현재 시각'
    git commit -m (date '+%F %T') $argv
end
