package com.campusevents.service;

import com.campusevents.common.BusinessException;
import com.campusevents.dto.auth.LoginRequest;
import com.campusevents.dto.auth.LoginResponse;
import com.campusevents.dto.auth.UserProfile;
import com.campusevents.entity.AppUser;
import com.campusevents.mapper.AppUserMapper;
import com.campusevents.security.JwtService;
import com.campusevents.security.UserPrincipal;
import org.springframework.http.HttpStatus;
import org.springframework.security.authentication.AuthenticationManager;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.AuthenticationException;
import org.springframework.stereotype.Service;

@Service
public class AuthService {

    private final AuthenticationManager authenticationManager;
    private final AppUserMapper userMapper;
    private final JwtService jwtService;

    public AuthService(
            AuthenticationManager authenticationManager,
            AppUserMapper userMapper,
            JwtService jwtService
    ) {
        this.authenticationManager = authenticationManager;
        this.userMapper = userMapper;
        this.jwtService = jwtService;
    }

    public LoginResponse login(LoginRequest request) {
        try {
            Authentication authentication = authenticationManager.authenticate(
                    new UsernamePasswordAuthenticationToken(request.username(), request.password())
            );
            UserPrincipal principal = (UserPrincipal) authentication.getPrincipal();
            AppUser user = userMapper.selectById(principal.getId());
            if (user == null) {
                throw new BusinessException(HttpStatus.UNAUTHORIZED, "用户不存在");
            }
            String token = jwtService.generateToken(principal);
            return new LoginResponse(token, "Bearer", jwtService.getExpirationSeconds(), UserProfile.from(user));
        } catch (AuthenticationException ex) {
            throw new BusinessException(HttpStatus.UNAUTHORIZED, "用户名或密码错误");
        }
    }

    public UserProfile currentUser(UserPrincipal principal) {
        AppUser user = userMapper.selectById(principal.getId());
        if (user == null) {
            throw new BusinessException(HttpStatus.UNAUTHORIZED, "用户不存在");
        }
        return UserProfile.from(user);
    }
}
