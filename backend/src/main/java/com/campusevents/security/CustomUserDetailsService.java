package com.campusevents.security;

import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.campusevents.entity.AppUser;
import com.campusevents.mapper.AppUserMapper;
import org.springframework.security.core.userdetails.UserDetails;
import org.springframework.security.core.userdetails.UserDetailsService;
import org.springframework.security.core.userdetails.UsernameNotFoundException;
import org.springframework.stereotype.Service;

@Service
public class CustomUserDetailsService implements UserDetailsService {

    private final AppUserMapper userMapper;

    public CustomUserDetailsService(AppUserMapper userMapper) {
        this.userMapper = userMapper;
    }

    @Override
    public UserDetails loadUserByUsername(String username) throws UsernameNotFoundException {
        AppUser user = userMapper.selectOne(
                Wrappers.<AppUser>lambdaQuery().eq(AppUser::getUsername, username)
        );
        if (user == null) {
            throw new UsernameNotFoundException("用户不存在");
        }
        return new UserPrincipal(user);
    }
}
